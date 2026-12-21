import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'subagents_catalog.dart';
import 'command_runner_page.dart';
import 'image_recognition_page.dart';
import 'network_lab_page.dart';

const _agentEndpoint = 'https://etuza-tunnel-plus-web-etuzakis-projects.vercel.app/api/ai-chat';

class AgentStudioPage extends StatefulWidget {
  const AgentStudioPage({super.key});
  @override
  State<AgentStudioPage> createState() => _AgentStudioPageState();
}

class _AgentStudioPageState extends State<AgentStudioPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _search = TextEditingController();
  final _http = HttpClient();
  bool _checking = true, _busy = false, _admin = false;
  String? _error, _notice;
  List<Map<String, dynamic>> _installedSkills = [], _results = [], _customConnectors = [];
  Map<String, dynamic> _prefs = {
    'thinking_mode': 'hardest',
    'browser_enabled': true,
    'browser_write_requires_confirmation': true,
    'skills_require_approval': true,
    'connector_actions_require_confirmation': true,
    'auto_downloads_enabled': false,
  };

  SupabaseClient get db => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    final user = db.auth.currentUser;
    _admin = user?.appMetadata['role'] == 'admin';
    _checking = false;
    if (_admin) _load();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _search.dispose();
    _http.close(force: true);
    super.dispose();
  }

  Future<Map<String, dynamic>> _call(String action, [Map<String, dynamic> values = const {}]) async {
    final token = db.auth.currentSession?.accessToken;
    if (token == null) throw Exception('Admin login inahitajika.');
    final req = await _http.postUrl(Uri.parse(_agentEndpoint));
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer ' + token);
    req.headers.contentType = ContentType.json;
    req.add(utf8.encode(jsonEncode({'agentAction': action, ...values})));
    final res = await req.close().timeout(const Duration(seconds: 35));
    final raw = await res.transform(utf8.decoder).join();
    final data = jsonDecode(raw);
    if (res.statusCode < 200 || res.statusCode >= 300 || data is! Map || data['success'] == false) {
      throw Exception(data is Map ? (data['error']?.toString() ?? 'Ombi limeshindikana.') : 'Server error.');
    }
    return Map<String, dynamic>.from(data);
  }

  Future<void> _login() async {
    setState(() { _busy = true; _error = null; });
    try {
      final result = await db.auth.signInWithPassword(email: _email.text.trim(), password: _password.text);
      _password.clear();
      if (result.user?.appMetadata['role'] != 'admin') {
        await db.auth.signOut();
        throw Exception('Akaunti hii si ETUZA admin.');
      }
      setState(() { _admin = true; _busy = false; _notice = 'Admin session imeunganishwa.'; });
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() { _busy = false; _error = e.toString().replaceFirst('Exception: ', ''); });
    }
  }

  Future<void> _load() async {
    setState(() { _busy = true; _error = null; });
    try {
      final values = await Future.wait([
        _call('workspace_skills_list'),
        _call('workspace_connectors_list'),
        _call('workspace_preferences_get'),
      ]);
      if (!mounted) return;
      setState(() {
        _installedSkills = (values[0]['skills'] as List? ?? []).whereType<Map>().map((e) => Map<String,dynamic>.from(e)).toList();
        _customConnectors = (values[1]['connectors'] as List? ?? []).whereType<Map>().map((e) => Map<String,dynamic>.from(e)).toList();
        if (values[2]['preferences'] is Map) _prefs = Map<String,dynamic>.from(values[2]['preferences']);
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _busy = false; _error = e.toString().replaceFirst('Exception: ', ''); });
    }
  }

  Future<void> _searchSkills() async {
    if (_search.text.trim().length < 2) return;
    setState(() { _busy = true; _error = null; _results = []; });
    try {
      final data = await _call('workspace_skills_search', {'query': _search.text.trim()});
      if (!mounted) return;
      setState(() {
        _results = (data['results'] as List? ?? []).whereType<Map>().map((e) => Map<String,dynamic>.from(e)).toList();
        _busy = false;
        _notice = 'Skills marketplace search imekamilika.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _busy = false; _error = e.toString().replaceFirst('Exception: ', ''); });
    }
  }

  Future<void> _importSkill(Map<String,dynamic> item) async {
    setState(() { _busy = true; _error = null; });
    try {
      final data = await _call('workspace_skills_import', {'skillId': item['id'].toString()});
      await _load();
      if (mounted) setState(() { _busy = false; _notice = data['message']?.toString() ?? 'Skill imehifadhiwa kwa ukaguzi.'; });
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = e.toString().replaceFirst('Exception: ', ''); });
    }
  }

  Future<void> _reviewSkill(Map<String,dynamic> item) async {
    try {
      final data = await _call('workspace_skill_get', {'id': item['id'].toString()});
      final skill = Map<String,dynamic>.from(data['skill']);
      final manifest = skill['manifest'] is Map
          ? Map<String,dynamic>.from(skill['manifest'])
          : <String,dynamic>{};
      final auditInfo = manifest['security_audit'] is Map
          ? Map<String,dynamic>.from(manifest['security_audit'])
          : <String,dynamic>{};
      final auditRows = (auditInfo['audits'] as List? ?? [])
          .whereType<Map>()
          .map((value) => Map<String,dynamic>.from(value))
          .toList();
      if (!mounted) return;
      final approve = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(skill['name'].toString()),
          content: SizedBox(
            width: 520, height: MediaQuery.of(ctx).size.height * .58,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Maelekezo ya Skill yametoka nje. Yakague. Code/scripts hazitaendeshwa moja kwa moja.', style: TextStyle(color: Colors.orangeAccent, fontSize: 12)),
              const SizedBox(height: 10),
              const Text('Security audit', style: TextStyle(fontWeight: FontWeight.bold)),
              if (auditRows.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 4, bottom: 8),
                  child: Text('Hakuna audit report iliyopatikana bado. Fanya ukaguzi wa maudhui kwa mkono.', style: TextStyle(fontSize: 11, color: Colors.white70)),
                )
              else
                ...auditRows.take(8).map((audit) {
                  final provider = audit['provider']?.toString() ?? 'Security scan';
                  final status = audit['status']?.toString() ?? 'unknown';
                  final risk = audit['riskLevel']?.toString() ?? 'N/A';
                  final detail = audit['summary']?.toString() ?? '';
                  final color = status == 'pass' ? Colors.greenAccent : status == 'fail' ? Colors.redAccent : Colors.orangeAccent;
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('$provider: $status • risk $risk${detail.isEmpty ? '' : ' — $detail'}',
                      style: TextStyle(fontSize: 11, color: color)),
                  );
                }),
              const Divider(height: 18),
              Expanded(child: SingleChildScrollView(child: SelectableText(skill['skill_md']?.toString() ?? 'SKILL.md haipo.'))),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx,false), child: const Text('Funga')),
            if (skill['status'] == 'pending_review')
              FilledButton(onPressed: () => Navigator.pop(ctx,true), child: const Text('Approve & Install')),
          ],
        ),
      );
      if (approve == true) {
        await _call('workspace_skill_approve', {'id': item['id'].toString()});
        await _load();
        if (mounted) setState(() => _notice = 'Skill imeidhinishwa.');
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: Text(title), content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx,false), child: const Text('Ghairi')),
          FilledButton(onPressed: () => Navigator.pop(ctx,true), child: const Text('Thibitisha')),
        ],
      )) ?? false;

  Future<void> _removeSkill(Map<String,dynamic> item) async {
    if (!await _confirm('Futa Skill?', 'Skill hii itaondolewa kwenye maktaba.')) return;
    try {
      await _call('workspace_skill_delete', {'id': item['id'].toString(), 'confirmed': true});
      await _load();
    } catch (e) { if (mounted) setState(() => _error = e.toString()); }
  }

  Future<void> _toggleSkill(Map<String,dynamic> item) async {
    try {
      await _call(item['enabled'] == true ? 'workspace_skill_disable' : 'workspace_skill_approve',
          {'id': item['id'].toString()});
      await _load();
    } catch (e) { if (mounted) setState(() => _error = e.toString()); }
  }

  Future<void> _connectorEditor([Map<String,dynamic>? old]) async {
    final name = TextEditingController(text: old?['name']?.toString() ?? '');
    final slug = TextEditingController(text: old?['slug']?.toString() ?? '');
    final desc = TextEditingController(text: old?['description']?.toString() ?? '');
    final base = TextEditingController(text: old?['base_url']?.toString() ?? '');
    final secret = TextEditingController();
    final header = TextEditingController(text: old?['auth_header_name']?.toString() ?? 'Authorization');
    final spec = TextEditingController(text: old?['openapi_spec'] is Map
        ? const JsonEncoder.withIndent('  ').convert(old!['openapi_spec'])
        : '{"openapi":"3.1.0","info":{"title":"My API","version":"1.0.0"},"paths":{}}');
    String authType = old?['auth_type']?.toString() ?? 'none';
    String? error;
    final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(
      builder: (ctx,setDialog) => AlertDialog(
        title: Text(old == null ? 'Ongeza Custom Connector' : 'Hariri Connector'),
        content: SizedBox(width: 560, height: MediaQuery.of(ctx).size.height * .68,
          child: ListView(children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Jina')),
            TextField(controller: slug, decoration: const InputDecoration(labelText: 'Slug lowercase')),
            TextField(controller: desc, decoration: const InputDecoration(labelText: 'Maelezo')),
            TextField(controller: base, decoration: const InputDecoration(labelText: 'HTTPS Base URL')),
            DropdownButtonFormField<String>(
              value: authType, decoration: const InputDecoration(labelText: 'Authentication'),
              items: const [
                DropdownMenuItem(value:'none',child:Text('None')),
                DropdownMenuItem(value:'bearer',child:Text('Bearer')),
                DropdownMenuItem(value:'api_key',child:Text('API key')),
                DropdownMenuItem(value:'basic',child:Text('Basic')),
                DropdownMenuItem(value:'oauth2',child:Text('OAuth 2')),
              ],
              onChanged: (v) => setDialog(() => authType = v ?? 'none'),
            ),
            TextField(controller: header, decoration: const InputDecoration(labelText: 'Auth header')),
            TextField(controller: secret, obscureText: true, decoration: InputDecoration(labelText: old == null ? 'API secret' : 'New secret (optional)')),
            TextField(controller: spec, minLines: 5, maxLines: 12, style: const TextStyle(fontFamily:'monospace',fontSize:11),
              decoration: const InputDecoration(labelText:'OpenAPI JSON',border:OutlineInputBorder())),
            if (error != null) Text(error!, style: const TextStyle(color: Colors.redAccent)),
            const Text('Secret husimbwa AES-256-GCM kwenye server. Weka ETUZA_CONNECTOR_ENCRYPTION_KEY kwenye Vercel.', style: TextStyle(fontSize:11,color:Colors.white60)),
          ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx,false), child: const Text('Ghairi')),
          FilledButton(onPressed: () {
            try { jsonDecode(spec.text); setDialog(() => error = null); Navigator.pop(ctx,true); }
            catch (_) { setDialog(() => error = 'OpenAPI JSON si sahihi.'); }
          }, child: const Text('Hifadhi kwa review')),
        ],
      ),
    ));
    if (ok == true) {
      try {
        await _call('workspace_connector_save', {
          if (old != null) 'id': old['id'].toString(),
          'name':name.text.trim(),'slug':slug.text.trim(),'description':desc.text.trim(),
          'baseUrl':base.text.trim(),'authType':authType,'authHeaderName':header.text.trim(),
          'secret':secret.text,'openapiSpec':jsonDecode(spec.text),
        });
        await _load();
        if (mounted) setState(() => _notice = 'Connector imehifadhiwa Pending Review.');
      } catch (e) { if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ','')); }
    }
    name.dispose(); slug.dispose(); desc.dispose(); base.dispose(); secret.dispose(); header.dispose(); spec.dispose();
  }

  Future<void> _toggleConnector(Map<String,dynamic> item) async {
    try {
      await _call(item['enabled'] == true ? 'workspace_connector_disable' : 'workspace_connector_approve',
          {'id':item['id'].toString()});
      await _load();
    } catch (e) { if (mounted) setState(() => _error = e.toString()); }
  }

  Future<void> _removeConnector(Map<String,dynamic> item) async {
    if (!await _confirm('Futa Connector?', 'Connector hii itaondolewa.')) return;
    try {
      await _call('workspace_connector_delete', {'id':item['id'].toString(),'confirmed':true});
      await _load();
    } catch (e) { if (mounted) setState(() => _error = e.toString()); }
  }

  Future<void> _savePrefs() async {
    setState(() { _busy = true; _error = null; });
    try {
      await _call('workspace_preferences_save', _prefs);
      if (mounted) setState(() { _busy = false; _notice = 'Mipangilio imehifadhiwa.'; });
    } catch (e) {
      if (mounted) setState(() { _busy = false; _error = e.toString(); });
    }
  }

  Widget _skills() => ListView(padding: const EdgeInsets.all(14), children: [
    const Text('Tafuta Skills online', style: TextStyle(fontSize:17,fontWeight:FontWeight.bold)),
    const SizedBox(height:8),
    Row(children:[
      Expanded(child:TextField(controller:_search,onSubmitted:(_)=>_searchSkills(),decoration:const InputDecoration(hintText:'Mfano: browser automation, PDF...',prefixIcon:Icon(Icons.search),border:OutlineInputBorder()))),
      IconButton.filled(onPressed:_busy?null:_searchSkills,icon:const Icon(Icons.search)),
    ]),
    ..._results.map((item)=>Card(child:ListTile(
      title:Text(item['name']?.toString()??'Skill'),
      subtitle:Text((item['source']?.toString()??'')+' • '+(item['description']?.toString()??''),maxLines:2,overflow:TextOverflow.ellipsis),
      trailing:IconButton(onPressed:_busy?null:()=>_importSkill(item),icon:const Icon(Icons.download_for_offline_outlined)),
    ))),
    const Divider(height:28),
    Row(children:[const Expanded(child:Text('Installed / Pending Skills',style:TextStyle(fontSize:17,fontWeight:FontWeight.bold))),IconButton(onPressed:_busy?null:_load,icon:const Icon(Icons.refresh))]),
    if (_installedSkills.isEmpty) const Text('Bado hakuna Skill iliyohifadhiwa.'),
    ..._installedSkills.map((item)=>Card(child:ListTile(
      onTap:()=>_reviewSkill(item),
      leading:Icon(item['enabled']==true?Icons.verified:Icons.pending_outlined,color:item['enabled']==true?Colors.greenAccent:Colors.orangeAccent),
      title:Text(item['name']?.toString()??item['slug']?.toString()??'Skill'),
      subtitle:Text((item['source_type']?.toString()??'')+' • '+(item['status']?.toString()??'')),
      trailing:Row(mainAxisSize:MainAxisSize.min,children:[
        IconButton(onPressed:_busy?null:()=>_toggleSkill(item),icon:Icon(item['enabled']==true?Icons.pause_circle_outline:Icons.play_circle_outline)),
        IconButton(onPressed:_busy?null:()=>_removeSkill(item),icon:const Icon(Icons.delete_outline)),
      ]),
    ))),
  ]);

  Widget _connectors() => ListView(padding:const EdgeInsets.all(14),children:[
    Row(children:[const Expanded(child:Text('Custom Connectors',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold))),FilledButton.icon(onPressed:_busy?null:()=>_connectorEditor(),icon:const Icon(Icons.add),label:const Text('Ongeza'))]),
    const Text('REST APIs zenye OpenAPI JSON na authentication. Kila connector huanza Pending Review.',style:TextStyle(color:Colors.white70,fontSize:12)),
    if(_customConnectors.isEmpty) const Padding(padding:EdgeInsets.all(16),child:Text('Hakuna connector bado.')),
    ..._customConnectors.map((item)=>Card(child:ListTile(
      leading:const Icon(Icons.extension_outlined),
      title:Text(item['name']?.toString()??''),
      subtitle:Text((item['base_url']?.toString()??'')+' • '+(item['status']?.toString()??'')+' • '+(item['auth_type']?.toString()??'')),
      trailing:PopupMenuButton<String>(onSelected:(v){
        if(v=='edit')_connectorEditor(item);
        if(v=='toggle')_toggleConnector(item);
        if(v=='delete')_removeConnector(item);
      },itemBuilder:(_)=>[
        const PopupMenuItem(value:'edit',child:Text('Hariri')),
        PopupMenuItem(value:'toggle',child:Text(item['enabled']==true?'Disable':'Approve & Enable')),
        const PopupMenuItem(value:'delete',child:Text('Futa')),
      ]),
    ))),
    const SizedBox(height:10),
    const Text('Kumbuka: usajili na kuhifadhi OpenAPI definitions vipo; tool runner ya kuendesha operation za custom API inahitaji hatua tofauti ya SSRF-safe execution.',style:TextStyle(color:Colors.orangeAccent,fontSize:11)),
  ]);

  Widget _agentSettings() => ListView(padding:const EdgeInsets.all(14),children:[
    const Text('Agent preferences',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
    DropdownButtonFormField<String>(
      value:_prefs['thinking_mode']?.toString()??'hardest',
      decoration:const InputDecoration(labelText:'Thinking mode'),
      items:const[
        DropdownMenuItem(value:'fast',child:Text('Fast')),
        DropdownMenuItem(value:'balanced',child:Text('Balanced')),
        DropdownMenuItem(value:'deep',child:Text('Deep')),
        DropdownMenuItem(value:'hardest',child:Text('Hardest')),
      ],
      onChanged:(v)=>setState(()=>_prefs['thinking_mode']=v??'hardest'),
    ),
    SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Browser enabled'),value:_prefs['browser_enabled']==true,onChanged:(v)=>setState(()=>_prefs['browser_enabled']=v)),
    SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Thibitisha Browser write actions'),subtitle:const Text('Kabla ya submit, kutuma, kufuta au kubadilisha taarifa.'),value:_prefs['browser_write_requires_confirmation']!=false,onChanged:(v)=>setState(()=>_prefs['browser_write_requires_confirmation']=v)),
    SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Skills zinahitaji approval'),value:_prefs['skills_require_approval']!=false,onChanged:(v)=>setState(()=>_prefs['skills_require_approval']=v)),
    SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Connector calls zinahitaji approval'),value:_prefs['connector_actions_require_confirmation']!=false,onChanged:(v)=>setState(()=>_prefs['connector_actions_require_confirmation']=v)),
    SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Auto-downloads enabled'),subtitle:const Text('Default OFF; download za nje zinahitaji idhini.'),value:_prefs['auto_downloads_enabled']==true,onChanged:(v)=>setState(()=>_prefs['auto_downloads_enabled']=v)),
    const SizedBox(height:10),
    FilledButton.icon(onPressed:_busy?null:_savePrefs,icon:const Icon(Icons.save_outlined),label:const Text('Hifadhi')),
    const SizedBox(height:12),
    const Text('Hardest imehifadhiwa kama chaguo lako. Athari halisi inategemea model/provider kama inaunga mkono reasoning effort.',style:TextStyle(color:Colors.white60,fontSize:11)),
  ]);

  @override
  Widget build(BuildContext context) {
    if (_checking) return const Scaffold(body:Center(child:CircularProgressIndicator()));
    if (!_admin) return Scaffold(
      appBar:AppBar(title:const Text('ETUZA Agent Studio')),
      body:Center(child:SingleChildScrollView(padding:const EdgeInsets.all(22),child:ConstrainedBox(
        constraints:const BoxConstraints(maxWidth:420),
        child:Column(mainAxisSize:MainAxisSize.min,children:[
          const Icon(Icons.admin_panel_settings_outlined,size:50,color:Color(0xFF9A91FF)),
          const Text('Admin login inahitajika',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
          const SizedBox(height:8),
          const Text('Ingiza ETUZA admin account kusimamia Skills na Custom Connectors.'),
          const SizedBox(height:16),
          TextField(controller:_email,keyboardType:TextInputType.emailAddress,decoration:const InputDecoration(labelText:'Admin email')),
          const SizedBox(height:10),
          TextField(controller:_password,obscureText:true,decoration:const InputDecoration(labelText:'Password')),
          const SizedBox(height:12),
          SizedBox(width:double.infinity,child:FilledButton(onPressed:_busy?null:_login,child:Text(_busy?'Inaingia...':'Ingia kama admin'))),
          if(_error!=null)Text(_error!,style:const TextStyle(color:Colors.orangeAccent)),
        ]),
      ))),
    );

    return DefaultTabController(length:7,child:Scaffold(
      appBar:AppBar(title:const Text('ETUZA Agent Studio'),actions:[IconButton(onPressed:_busy?null:_load,icon:const Icon(Icons.refresh))],
        bottom:const TabBar(isScrollable:true,tabs:[Tab(icon:Icon(Icons.auto_awesome_outlined),text:'Skills'),Tab(icon:Icon(Icons.extension_outlined),text:'Connectors'),Tab(icon:Icon(Icons.psychology_outlined),text:'Agent'),Tab(icon:Icon(Icons.hub_outlined),text:'Subagents'),Tab(icon:Icon(Icons.terminal),text:'Terminal'),Tab(icon:Icon(Icons.document_scanner_outlined),text:'Image AI'),Tab(icon:Icon(Icons.network_check),text:'Network Lab')])),
      body:Column(children:[
        if(_busy)const LinearProgressIndicator(minHeight:2),
        if(_error!=null)Container(width:double.infinity,color:const Color(0xFF3B241D),padding:const EdgeInsets.all(8),child:Text(_error!,style:const TextStyle(color:Colors.orangeAccent,fontSize:12))),
        if(_notice!=null)Container(width:double.infinity,color:const Color(0xFF173329),padding:const EdgeInsets.all(8),child:Text(_notice!,style:const TextStyle(color:Colors.greenAccent,fontSize:12))),
        Expanded(child:TabBarView(children:[_skills(),_connectors(),_agentSettings(),const SubagentsCatalogPage(),CommandRunnerPage(endpoint:_agentEndpoint),const ImageRecognitionPage(),const NetworkLabPage()])),
      ]),
    ));
  }
}
