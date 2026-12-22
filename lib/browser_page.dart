import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

class BrowserPage extends StatefulWidget {
  const BrowserPage({super.key, required this.onAskAi, required this.onPlanBrowserActions, this.initialUrl, this.initialTask});
  final String? initialUrl;
  final String? initialTask;
  final Future<String> Function(String pageText) onAskAi;
  final Future<String> Function(String task, String domSnapshot) onPlanBrowserActions;

  @override
  State<BrowserPage> createState() => _BrowserPageState();
}

class _BrowserPageState extends State<BrowserPage> {
  late final WebViewController controller;
  final address = TextEditingController();
  final taskController = TextEditingController();
  bool planning = false;
  String? planNotice;
  bool loading = true;
  int progress = 0;
  String? pageError;
  bool askingAi = false;
  bool _initialTaskStarted = false;
  String? aiReply;

  @override
  void initState() {
    super.initState();
    taskController.text = widget.initialTask ?? '';
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (value) {
          if (mounted) setState(() { progress = value; loading = value < 100; });
        },
        onPageStarted: (url) {
          if (mounted) setState(() { address.text = url; pageError = null; loading = true; });
        },
        onPageFinished: (url) {
          if (mounted) {
            setState(() { address.text = url; loading = false; progress = 100; });
            if (!_initialTaskStarted && (widget.initialTask?.trim().isNotEmpty ?? false)) {
              _initialTaskStarted = true;
              Future.delayed(const Duration(milliseconds: 650), () {
                if (mounted) runBrowserTask();
              });
            }
          }
        },
        onWebResourceError: (error) {
          if (error.isForMainFrame == true && mounted) {
            setState(() { pageError = error.description; loading = false; });
          }
        },
      ))
      ..loadRequest(Uri.parse(widget.initialUrl ?? 'https://www.google.com'));
  }

  @override
  void dispose() {
    address.dispose();
    taskController.dispose();
    super.dispose();
  }

  Future<void> navigate([String? raw]) async {
    final value = (raw ?? address.text).trim();
    if (value.isEmpty) return;
    Uri uri;
    final parsed = Uri.tryParse(value);
    if (parsed != null && parsed.hasScheme && (parsed.scheme == 'https' || parsed.scheme == 'http')) {
      uri = parsed;
    } else if (value.contains('.') && !value.contains(' ')) {
      uri = Uri.parse('https://$value');
    } else {
      uri = Uri.https('www.google.com', '/search', {'q': value});
    }
    FocusScope.of(context).unfocus();
    setState(() { loading = true; pageError = null; aiReply = null; });
    await controller.loadRequest(uri);
  }

  Future<void> askAi() async {
    if (askingAi) return;
    setState(() { askingAi = true; aiReply = null; });
    try {
      final raw = await controller.runJavaScriptReturningResult(
        "document.body ? document.body.innerText : ''",
      );
      var pageText = raw.toString();
      try {
        final decoded = jsonDecode(pageText);
        if (decoded is String) pageText = decoded;
      } catch (_) {}
      if (pageText.trim().isEmpty) throw Exception('Ukurasa huu hauna maandishi yanayosomeka.');
      final reply = await widget.onAskAi(pageText);
      if (mounted) setState(() => aiReply = reply);
    } catch (e) {
      if (mounted) setState(() => aiReply = 'Imeshindikana kusoma ukurasa: $e');
    } finally {
      if (mounted) setState(() => askingAi = false);
    }
  }


  Future<Map<String, dynamic>> _domSnapshot() async {
    const script = r"""
      (() => {
        const visible = el => {
          const s = getComputedStyle(el), r = el.getBoundingClientRect();
          return s && s.display !== 'none' && s.visibility !== 'hidden' && r.width > 0 && r.height > 0;
        };
        const risky = /\b(delete|remove|pay|payment|purchase|buy now|submit|send|publish|share|unsubscribe|logout)\b/i;
        const nodes = [...document.querySelectorAll('a[href],button,input:not([type=password]):not([type=hidden]):not([type=file]),textarea,select,[role=button],[onclick]')].filter(visible).slice(0,70);
        const elements = nodes.map((el,i) => {
          el.setAttribute('data-etuza-id',String(i+1));
          const tag=el.tagName.toLowerCase(), type=(el.getAttribute('type')||'').toLowerCase();
          const text=(el.innerText||el.getAttribute('aria-label')||el.title||el.placeholder||'').trim().slice(0,120);
          const options=tag==='select'?[...el.options].slice(0,20).map(o=>({value:o.value,text:(o.innerText||'').trim().slice(0,70)})):[];
          return {id:i+1,tag,type,text,placeholder:el.getAttribute('placeholder')||'',href:tag==='a'?(el.href||'').slice(0,300):'',disabled:!!el.disabled,formSubmit:type==='submit'||!!(el.form&&tag==='button'),blocked:risky.test(text),options};
        });
        return JSON.stringify({url:location.href,title:document.title,pageText:(document.body?.innerText||'').slice(0,6000),elements});
      })()
    """;
    final raw = await controller.runJavaScriptReturningResult(script);
    var value = raw.toString();
    try { final decoded=jsonDecode(value); if(decoded is String) value=decoded; } catch (_) {}
    final decoded=jsonDecode(value);
    if(decoded is! Map) throw Exception('DOM snapshot haijasomeka.');
    return Map<String,dynamic>.from(decoded);
  }

  Future<String> _runDomAction(Map<String,dynamic> action) async {
    if(action['type']=='scroll') {
      final direction=action['direction']=='up'?-1:1;
      final raw=action['amount'];
      final amount=raw is num?raw.toInt().clamp(100,1000):500;
      await controller.runJavaScript('window.scrollBy(0,'+(direction*amount).toString()+')');
      return 'Scrolled';
    }
    final payload=jsonEncode({'id':action['element_id'],'type':action['type'],'text':action['text']??'','value':action['value']??''});
    final script="""
      (() => {
        const p=$payload, el=document.querySelector('[data-etuza-id="'+p.id+'"]');
        if(!el)return 'NOT_FOUND';
        const tag=el.tagName.toLowerCase(), type=(el.getAttribute('type')||'').toLowerCase();
        if(['password','hidden','file'].includes(type)||el.disabled)return 'BLOCKED';
        if(p.type==='click'||p.type==='submit'){
          const label=(el.innerText||el.getAttribute('aria-label')||el.title||'').toLowerCase();
          if(/delete|remove|pay|payment|purchase|buy now|publish|unsubscribe|logout/.test(label))return 'BLOCKED';
          const isSubmit=type==='submit'||el.getAttribute('role')==='submit'||!!(el.form&&tag==='button');
          if(isSubmit&&p.type!=='submit')return 'BLOCKED_FORM';
          if(p.type==='submit'&&!isSubmit)return 'NOT_A_FORM_SUBMIT';
          el.click(); return p.type==='submit'?'SUBMITTED':'CLICKED';
        }
        if(p.type==='type'){
          if(!['input','textarea'].includes(tag))return 'WRONG_FIELD';
          const proto=tag==='textarea'?HTMLTextAreaElement.prototype:HTMLInputElement.prototype;
          const setter=Object.getOwnPropertyDescriptor(proto,'value')?.set;
          if(!setter)return 'FAILED';
          setter.call(el,p.text);el.dispatchEvent(new Event('input',{bubbles:true}));el.dispatchEvent(new Event('change',{bubbles:true}));
          return 'TYPED';
        }
        if(p.type==='select'){
          if(tag!=='select'||![...el.options].some(o=>o.value===p.value))return 'WRONG_OPTION';
          el.value=p.value;el.dispatchEvent(new Event('change',{bubbles:true}));return 'SELECTED';
        }
        if(p.type==='extract')return (el.innerText||'').slice(0,2000);
        return 'UNKNOWN';
      })()
    """;
    final raw=await controller.runJavaScriptReturningResult(script);
    var value=raw.toString();
    try { final decoded=jsonDecode(value); if(decoded is String)value=decoded; } catch (_) {}
    if(value=='BLOCKED' || value=='BLOCKED_FORM')throw Exception('Action imezuiwa kwa usalama.');
    if(['NOT_FOUND','WRONG_FIELD','WRONG_OPTION','FAILED'].contains(value))throw Exception('DOM action imeshindwa: '+value);
    return value;
  }

  Future<void> runBrowserTask() async {
    final task=taskController.text.trim();
    final closeRequest = RegExp(r'\\b(close|funga|exit|rudi kwenye chat)\\b', caseSensitive: false).hasMatch(task) &&
        RegExp(r'\\b(browser|dirisha)\\b', caseSensitive: false).hasMatch(task);
    if (closeRequest) {
      if (mounted) Navigator.of(context).maybePop();
      return;
    }
    if(task.length<3||planning||loading)return;
    setState((){planning=true;planNotice=null;});
    try{
      final snapshot=await _domSnapshot();
      final response=await widget.onPlanBrowserActions(task,jsonEncode(snapshot));
      var raw=response.trim();
      final start=raw.indexOf('{'),end=raw.lastIndexOf('}');
      if(start>=0&&end>start)raw=raw.substring(start,end+1);
      final decoded=jsonDecode(raw);
      if(decoded is! Map||decoded['actions'] is! List)throw Exception('AI haikurudisha JSON sahihi.');
      final actions=(decoded['actions'] as List).whereType<Map>().map((v)=>Map<String,dynamic>.from(v)).take(6).toList();
      const allowed={'click','type','select','scroll','extract','submit'};
      for(final a in actions){
        if(!allowed.contains(a['type']))throw Exception('DOM action isiyoruhusiwa.');
        if(a['type']!='scroll'&&(a['element_id'] is! int||a['element_id']<1||a['element_id']>70))throw Exception('Element ID si sahihi.');
        if(a['type']=='type'&&a['text'] is! String)throw Exception('Type action si sahihi.');
        if(a['type']=='select'&&a['value'] is! String)throw Exception('Select action si sahihi.');
      }
      if(!mounted)return;
      if(actions.isEmpty){setState(()=>planNotice=decoded['explanation']?.toString()??'Hakuna DOM action iliyopendekezwa.');return;}
      final elementMap = <int, Map<String,dynamic>>{};
      final rawElements = snapshot['elements'];
      if (rawElements is List) {
        for (final item in rawElements.whereType<Map>()) {
          final element = Map<String,dynamic>.from(item);
          final id = element['id'];
          if (id is int) elementMap[id] = element;
        }
      }
      final requiresConfirmation = actions.any((action) {
        if (action['type'] == 'submit') return true;
        if (action['type'] != 'click') return false;
        final element = elementMap[action['element_id']];
        return element == null || element['tag'] != 'a' || element['blocked'] == true;
      });
      if (requiresConfirmation) {
        setState(()=>planning=false);
        final descriptions=actions.asMap().entries.map((e){
          final a=e.value, id=a['element_id']?.toString()??'';
          final kind=a['type'];
          final detail=kind=='type'?'andika kwenye field #'+id:kind=='select'?'chagua kwenye field #'+id:kind=='scroll'?'scroll':kind=='extract'?'soma element #'+id:kind=='submit'?'wasilisha form #'+id:'click element #'+id;
          return (e.key+1).toString()+'. '+detail;
        }).join('\\n');
        final approved=await showDialog<bool>(
          context:context,
          builder:(context)=>AlertDialog(
            title:const Text('Thibitisha hatua za Browser'),
            content:Text('Kazi: '+task+'\\n\\n'+descriptions+'\\n\\nKusoma, kutafuta, kuandika kwenye sehemu za kawaida, kuscroll na kufungua link salama hufanyika moja kwa moja. Vitendo vya kutuma au kubadilisha taarifa vinahitaji idhini yako. Password/OTP fields na malipo haviguswi.'),
            actions:[
              TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('Ghairi')),
              FilledButton(onPressed:()=>Navigator.pop(context,true),child:const Text('Idhinisha')),
            ],
          ),
        );
        if(approved!=true||!mounted)return;
      }
      setState(()=>planning=true);
      final results=<String>[];
      for(final action in actions){results.add(await _runDomAction(action));}
      if(mounted)setState(()=>planNotice='Browser Agent: '+results.join(' • '));
      taskController.clear();
    }catch(e){
      if(mounted)setState(()=>planNotice='Browser Agent imeshindwa: '+e.toString().replaceFirst('Exception: ',''));
    }finally{if(mounted)setState(()=>planning=false);}
  }

  Future<void> showAiReply() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF151B2B),
      builder: (context) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 18, 18, MediaQuery.of(context).viewInsets.bottom + 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(children: [Icon(Icons.auto_awesome, color: Color(0xFF9A91FF)), SizedBox(width: 8), Text('ETUZA AI • Browser', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17))]),
              const SizedBox(height: 14),
              ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.55), child: SingleChildScrollView(child: SelectableText(aiReply ?? '', style: const TextStyle(height: 1.5)))),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('ETUZA Browser', style: TextStyle(fontWeight: FontWeight.bold)),
      actions: [
        IconButton(tooltip: 'Back', onPressed: () async { if (await controller.canGoBack()) controller.goBack(); }, icon: const Icon(Icons.arrow_back)),
        IconButton(tooltip: 'Forward', onPressed: () async { if (await controller.canGoForward()) controller.goForward(); }, icon: const Icon(Icons.arrow_forward)),
        IconButton(tooltip: 'Reload', onPressed: () => controller.reload(), icon: const Icon(Icons.refresh)),
        IconButton(tooltip: 'Funga Browser', onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.close)),
      ],
    ),
    body: Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: Row(children: [
          Expanded(child: TextField(
            controller: address,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.go,
            onSubmitted: navigate,
            decoration: InputDecoration(
              hintText: 'Tafuta au weka anwani ya tovuti',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: const Color(0xFF151B2B),
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
            ),
          )),
          const SizedBox(width: 8),
          IconButton.filled(onPressed: navigate, icon: const Icon(Icons.arrow_forward)),
        ]),
      ),
      if (loading) LinearProgressIndicator(value: progress == 0 ? null : progress / 100, minHeight: 2),
      if (pageError != null)
        Padding(padding: const EdgeInsets.all(12), child: Text('Ukurasa haujafunguka: $pageError', style: const TextStyle(color: Colors.orangeAccent))),
      Expanded(child: WebViewWidget(controller: controller)),
      if (aiReply != null)
        ListTile(
          dense: true,
          leading: const Icon(Icons.auto_awesome, color: Color(0xFF9A91FF)),
          title: const Text('Jibu la ETUZA AI'),
          subtitle: Text(aiReply!, maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: showAiReply,
        ),
      if (planNotice != null)
        Padding(padding: const EdgeInsets.fromLTRB(12, 2, 12, 5), child: Text(planNotice!, style: const TextStyle(fontSize: 11, color: Colors.orangeAccent))),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
          child: Column(children: [
            Row(children: [
              Expanded(child: TextField(
                controller: taskController,
                minLines: 1,
                maxLines: 2,
                textInputAction: TextInputAction.go,
                onSubmitted: (_) => runBrowserTask(),
                decoration: InputDecoration(
                  hintText: 'Agiza Browser Agent, mfano: tafuta bidhaa ...',
                  filled: true,
                  fillColor: const Color(0xFF151B2B),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                ),
              )),
              const SizedBox(width: 7),
              IconButton.filled(
                tooltip: 'Panga na endesha DOM actions',
                onPressed: planning || loading ? null : runBrowserTask,
                icon: planning ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.smart_toy_outlined),
              ),
            ]),
            const SizedBox(height: 5),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: askingAi ? null : () async { await askAi(); if (mounted && aiReply != null) showAiReply(); },
                icon: askingAi ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_awesome),
                label: Text(askingAi ? 'ETUZA AI inasoma ukurasa...' : 'Uliza ETUZA AI kuhusu ukurasa huu'),
              ),
            ),
          ]),
        ),
      ),
    ]),
  );
}
