use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use serde_json::{json, Value};

fn read_arg(ptr: *const c_char) -> Result<String, String> {
    if ptr.is_null() { return Err("Missing argument".into()); }
    unsafe { CStr::from_ptr(ptr) }.to_str().map(str::to_owned).map_err(|_| "Invalid UTF-8".into())
}
fn make_result(value: Value) -> *mut c_char {
    CString::new(value.to_string()).unwrap_or_else(|_| CString::new("{\"success\":false,\"error\":\"Invalid response\"}").unwrap()).into_raw()
}

#[no_mangle]
pub extern "C" fn etuza_ai_chat(url: *const c_char, token: *const c_char, prompt: *const c_char, model: *const c_char) -> *mut c_char {
    let result = (|| -> Result<Value, String> {
        let url = read_arg(url)?;
        let token = read_arg(token)?;
        let prompt = read_arg(prompt)?;
        let model = read_arg(model)?;
        let agent = ureq::AgentBuilder::new().timeout(std::time::Duration::from_secs(60)).build();
        let response = agent.post(&url).set("Authorization", &format!("Bearer {token}"))
            .set("Content-Type", "application/json").set("Accept", "application/json")
            .send_json(json!({"text": prompt, "model": model}))
            .map_err(|e| format!("Network request failed: {e}"))?;
        let body: Value = response.into_json().map_err(|e| format!("Invalid gateway JSON: {e}"))?;
        if body.get("success").and_then(Value::as_bool) == Some(true) && body.get("reply").and_then(Value::as_str).is_some() { Ok(body) }
        else { Err(body.get("error").and_then(Value::as_str).unwrap_or("AI gateway returned an error").to_string()) }
    })();
    match result { Ok(value) => make_result(value), Err(error) => make_result(json!({"success": false, "error": error})) }
}

#[no_mangle]
pub extern "C" fn etuza_ai_free(ptr: *mut c_char) {
    if !ptr.is_null() { unsafe { drop(CString::from_raw(ptr)); } }
}
