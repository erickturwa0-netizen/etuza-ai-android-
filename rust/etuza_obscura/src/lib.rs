use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use std::sync::mpsc::{self, Receiver, Sender, SyncSender};
use std::sync::OnceLock;
use std::thread;
use std::time::Duration;

use serde_json::{json, Value};

#[cfg(target_os = "android")]
use obscura::{Browser, Page};

struct EngineJob {
    request: String,
    response: SyncSender<String>,
}

static ENGINE_WORKER: OnceLock<Result<Sender<EngineJob>, String>> = OnceLock::new();

fn engine_worker() -> Result<&'static Sender<EngineJob>, String> {
    match ENGINE_WORKER.get_or_init(|| {
        let (sender, receiver) = mpsc::channel::<EngineJob>();
        thread::Builder::new()
            .name("etuza-obscura-engine".to_string())
            .spawn(move || worker_loop(receiver))
            .map_err(|error| format!("Cannot start Obscura worker: {error}"))?;
        Ok(sender)
    }) {
        Ok(sender) => Ok(sender),
        Err(error) => Err(error.clone()),
    }
}

#[cfg(target_os = "android")]
fn worker_loop(receiver: Receiver<EngineJob>) {
    let runtime = match tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()
    {
        Ok(runtime) => runtime,
        Err(error) => {
            while let Ok(job) = receiver.recv() {
                let _ = job.response.send(error_json(format!("Tokio runtime failed: {error}")).to_string());
            }
            return;
        }
    };

    // Browser and Page stay on this dedicated thread. Page contains interior
    // mutable state and is deliberately never moved across threads.
    let mut browser: Option<Browser> = None;
    let mut page: Option<Page> = None;
    let mut storage_dir: Option<String> = None;

    while let Ok(job) = receiver.recv() {
        let response = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
            runtime.block_on(handle_request(
                &job.request,
                &mut browser,
                &mut page,
                &mut storage_dir,
            ))
        }))
        .unwrap_or_else(|_| Err("Obscura engine panicked; use the WebView fallback.".to_string()));

        let payload = match response {
            Ok(value) => value.to_string(),
            Err(error) => error_json(error).to_string(),
        };
        let _ = job.response.send(payload);
    }
}

#[cfg(not(target_os = "android"))]
fn worker_loop(receiver: Receiver<EngineJob>) {
    while let Ok(job) = receiver.recv() {
        let response = error_json(
            "The embedded Obscura engine is packaged only for supported Android ARM64 devices.".to_string()
        ).to_string();
        let _ = job.response.send(response);
    }
}

#[cfg(target_os = "android")]
async fn handle_request(
    raw: &str,
    browser: &mut Option<Browser>,
    page: &mut Option<Page>,
    storage_dir: &mut Option<String>,
) -> Result<Value, String> {
    let request: Value = serde_json::from_str(raw)
        .map_err(|error| format!("Invalid Obscura request JSON: {error}"))?;
    let operation = request
        .get("op")
        .and_then(Value::as_str)
        .ok_or_else(|| "Missing Obscura operation.".to_string())?;

    match operation {
        "status" => Ok(json!({
            "success": true,
            "engine": "obscura-rust",
            "state": if page.is_some() { "page-ready" } else { "ready" }
        })),
        "navigate" => {
            let raw_url = request
                .get("url")
                .and_then(Value::as_str)
                .ok_or_else(|| "Missing navigation URL.".to_string())?;
            let parsed = url::Url::parse(raw_url)
                .map_err(|_| "URL is not valid.".to_string())?;
            if !matches!(parsed.scheme(), "http" | "https") {
                return Err("Only HTTP and HTTPS navigation are allowed.".to_string());
            }

            ensure_page(request.get("storage_dir").and_then(Value::as_str), browser, page, storage_dir).await?;
            let current_page = page.as_mut().ok_or_else(|| "Obscura page is unavailable.".to_string())?;
            current_page
                .goto(parsed.as_str())
                .await
                .map_err(|error| format!("Obscura navigation failed: {error}"))?;
            current_page.settle(600).await;
            let snapshot = snapshot_page(current_page)?;
            Ok(json!({
                "success": true,
                "engine": "obscura-rust",
                "snapshot": snapshot
            }))
        }
        "snapshot" => {
            let current_page = page.as_ref().ok_or_else(|| "Obscura page has not been opened yet.".to_string())?;
            Ok(json!({
                "success": true,
                "engine": "obscura-rust",
                "snapshot": snapshot_page(current_page)?
            }))
        }
        "action" => {
            let current_page = page.as_mut().ok_or_else(|| "Obscura page has not been opened yet.".to_string())?;
            let result = execute_action(current_page, &request).await?;
            let snapshot = snapshot_page(current_page)?;
            Ok(json!({
                "success": true,
                "engine": "obscura-rust",
                "result": result,
                "snapshot": snapshot
            }))
        }
        "close" => {
            *page = None;
            *browser = None;
            *storage_dir = None;
            Ok(json!({"success": true, "engine": "obscura-rust", "state": "closed"}))
        }
        _ => Err(format!("Unsupported Obscura operation: {operation}")),
    }
}

#[cfg(target_os = "android")]
async fn ensure_page(
    requested_storage: Option<&str>,
    browser: &mut Option<Browser>,
    page: &mut Option<Page>,
    storage_dir: &mut Option<String>,
) -> Result<(), String> {
    if browser.is_none() {
        let mut builder = Browser::builder();
        if let Some(path) = requested_storage.filter(|value| !value.trim().is_empty()) {
            std::fs::create_dir_all(path)
                .map_err(|error| format!("Cannot create browser storage: {error}"))?;
            builder = builder.storage_dir(path.to_string());
            *storage_dir = Some(path.to_string());
        }
        let instance = builder
            .build()
            .map_err(|error| format!("Cannot initialize Obscura: {error}"))?;
        *browser = Some(instance);
    }

    if page.is_none() {
        let new_page = browser
            .as_ref()
            .ok_or_else(|| "Obscura browser is unavailable.".to_string())?
            .new_page()
            .await
            .map_err(|error| format!("Cannot open Obscura page: {error}"))?;
        *page = Some(new_page);
    }

    if let (Some(expected), Some(actual)) = (requested_storage, storage_dir.as_deref()) {
        if !expected.trim().is_empty() && expected != actual {
            return Err("Obscura storage directory cannot change during an active session.".to_string());
        }
    }
    Ok(())
}

#[cfg(target_os = "android")]
fn snapshot_page(page: &Page) -> Result<Value, String> {
    const SCRIPT: &str = r#"
      (() => {
        const risky = /\b(delete|remove|pay|payment|purchase|buy now|submit|send|publish|share|unsubscribe|logout)\b/i;
        const nodes = [...document.querySelectorAll(
          'a[href],button,input:not([type=password]):not([type=hidden]):not([type=file]),textarea,select,[role=button],[onclick]'
        )].slice(0,70);
        const elements = nodes.map((el,i) => {
          el.setAttribute('data-etuza-id', String(i+1));
          const tag = el.tagName.toLowerCase();
          const type = (el.getAttribute('type') || '').toLowerCase();
          const text = (el.innerText || el.getAttribute('aria-label') || el.title || el.placeholder || '').trim().slice(0,120);
          const options = tag === 'select'
            ? [...el.options].slice(0,20).map(o => ({value:o.value,text:(o.innerText||'').trim().slice(0,70)}))
            : [];
          return {
            id:i+1, tag, type, text,
            placeholder:el.getAttribute('placeholder') || '',
            href:tag === 'a' ? (el.href || '').slice(0,300) : '',
            disabled:!!el.disabled,
            blocked:type === 'submit' || risky.test(text),
            options
          };
        });
        return JSON.stringify({
          url:location.href,
          title:document.title,
          pageText:(document.body?.innerText || '').slice(0,6000),
          elements
        });
      })()
    "#;
    let value = page.evaluate(SCRIPT);
    let serialized = value
        .as_str()
        .ok_or_else(|| "Obscura returned a non-text DOM snapshot.".to_string())?;
    serde_json::from_str(serialized)
        .map_err(|error| format!("Could not decode Obscura DOM snapshot: {error}"))
}

#[cfg(target_os = "android")]
async fn execute_action(page: &mut Page, request: &Value) -> Result<String, String> {
    let action_type = request
        .get("type")
        .and_then(Value::as_str)
        .ok_or_else(|| "Missing browser action type.".to_string())?;

    if action_type == "scroll" {
        let direction = if request.get("direction").and_then(Value::as_str) == Some("up") { -1 } else { 1 };
        let amount = request
            .get("amount")
            .and_then(Value::as_i64)
            .unwrap_or(500)
            .clamp(100, 1000);
        page.evaluate(&format!("window.scrollBy(0, {})", direction * amount));
        page.settle(200).await;
        return Ok("Scrolled".to_string());
    }

    let element_id = request
        .get("element_id")
        .and_then(Value::as_u64)
        .filter(|value| (1..=70).contains(value))
        .ok_or_else(|| "Invalid browser element ID.".to_string())?;
    let payload = json!({
        "id": element_id,
        "type": action_type,
        "text": request.get("text").and_then(Value::as_str).unwrap_or(""),
        "value": request.get("value").and_then(Value::as_str).unwrap_or("")
    });
    let encoded = payload.to_string();
    let script = format!(r#"
      (() => {{
        const p = {encoded};
        const el = document.querySelector('[data-etuza-id="' + p.id + '"]');
        if (!el) return 'NOT_FOUND';
        const tag = el.tagName.toLowerCase();
        const type = (el.getAttribute('type') || '').toLowerCase();
        const fieldName = [el.name, el.id, el.getAttribute('autocomplete'), el.getAttribute('aria-label')]
          .filter(Boolean).join(' ').toLowerCase();
        if (['password','hidden','file','submit'].includes(type) || el.disabled || el.readOnly) return 'BLOCKED';
        if (/password|passwd|secret|token|one.?time.?code|otp|cvv|credit.?card|card.?number|pin/.test(fieldName)) return 'BLOCKED';
        if (p.type === 'click') {{
          const label = (el.innerText || el.getAttribute('aria-label') || el.title || '').toLowerCase();
          if (/delete|remove|pay|payment|purchase|buy now|submit|send|publish|share|unsubscribe|logout|follow|like|subscribe|invite|block|ban|transfer|withdraw|checkout|place order|add to cart|save changes|update profile|confirm/.test(label)) return 'BLOCKED';
          if (tag === 'a') {{
            const href = el.href || el.getAttribute('href') || '';
            if (!/^https?:\/\//i.test(href)) return 'BLOCKED_LINK';
          }}
          if (tag === 'button' && el.form) return 'BLOCKED_FORM';
          if (el.getAttribute('role') === 'submit' || (el.closest('form') && el.matches('button[type="submit"],input[type="submit"]'))) return 'BLOCKED_FORM';
          el.click();
          return 'CLICKED';
        }}
        if (p.type === 'type') {{
          if (!['input','textarea'].includes(tag)) return 'WRONG_FIELD';
          const proto = tag === 'textarea' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
          const setter = Object.getOwnPropertyDescriptor(proto,'value')?.set;
          if (!setter) return 'FAILED';
          setter.call(el,p.text);
          el.dispatchEvent(new Event('input',{{bubbles:true}}));
          el.dispatchEvent(new Event('change',{{bubbles:true}}));
          return 'TYPED';
        }}
        if (p.type === 'select') {{
          if (tag !== 'select' || ![...el.options].some(o => o.value === p.value)) return 'WRONG_OPTION';
          el.value = p.value;
          el.dispatchEvent(new Event('change',{{bubbles:true}}));
          return 'SELECTED';
        }}
        if (p.type === 'extract') return (el.innerText || '').slice(0,2000);
        return 'UNKNOWN';
      }})()
    "#);
    let value = page.evaluate(&script);
    let result = value.as_str().unwrap_or("UNKNOWN").to_string();
    match result.as_str() {
        "BLOCKED" | "BLOCKED_FORM" | "BLOCKED_LINK" => {
            return Err("Action imezuiwa kwa usalama.".to_string());
        }
        "NOT_FOUND" | "WRONG_FIELD" | "WRONG_OPTION" | "FAILED" | "UNKNOWN" => {
            return Err(format!("Obscura browser action failed: {result}"));
        }
        _ => {}
    }
    page.settle(500).await;
    Ok(result)
}

fn error_json(message: String) -> Value {
    json!({"success": false, "engine": "obscura-rust", "error": message})
}

fn response_string(value: Value) -> *mut c_char {
    let text = value.to_string();
    CString::new(text)
        .unwrap_or_else(|_| CString::new("{\"success\":false,\"error\":\"Invalid response\"}").unwrap())
        .into_raw()
}

fn run_command(raw: *const c_char) -> Value {
    if raw.is_null() {
        return error_json("Missing request.".to_string());
    }
    let request = match unsafe { CStr::from_ptr(raw) }.to_str() {
        Ok(value) => value.to_string(),
        Err(_) => return error_json("Request must be UTF-8.".to_string()),
    };
    let sender = match engine_worker() {
        Ok(value) => value,
        Err(error) => return error_json(error),
    };
    let (response_sender, response_receiver) = mpsc::sync_channel::<String>(1);
    if sender.send(EngineJob { request, response: response_sender }).is_err() {
        return error_json("Obscura worker is not available.".to_string());
    }
    match response_receiver.recv_timeout(Duration::from_secs(120)) {
        Ok(value) => serde_json::from_str(&value).unwrap_or_else(|_| error_json("Obscura returned invalid JSON.".to_string())),
        Err(error) => error_json(format!("Obscura request timed out or failed: {error}")),
    }
}

#[no_mangle]
pub extern "C" fn etuza_obscura_command(raw: *const c_char) -> *mut c_char {
    let response = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| run_command(raw)))
        .unwrap_or_else(|_| error_json("Obscura native bridge panicked.".to_string()));
    response_string(response)
}

#[no_mangle]
pub extern "C" fn etuza_obscura_free(ptr: *mut c_char) {
    if !ptr.is_null() {
        unsafe { drop(CString::from_raw(ptr)); }
    }
}
