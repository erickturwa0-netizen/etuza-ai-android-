import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class EtuzaSubagent {
  const EtuzaSubagent(this.id, this.name, this.group, this.description,
      {this.safety = 'standard'});
  final String id;
  final String name;
  final String group;
  final String description;
  final String safety;
}

const etuzaSubagents = <EtuzaSubagent>[
  // Research & intelligence (6)
  EtuzaSubagent('research_lead','Research Lead','Research & Intelligence','Hupanga utafiti, hugawa maswali na kuunganisha ushahidi.'),
  EtuzaSubagent('web_researcher','Web Researcher','Research & Intelligence','Hutafuta taarifa za umma na kulinganisha vyanzo.'),
  EtuzaSubagent('fact_checker','Fact Checker','Research & Intelligence','Hukagua madai, tarehe na uaminifu wa vyanzo.'),
  EtuzaSubagent('news_analyst','News Analyst','Research & Intelligence','Huchambua habari na kutoa muhtasari wenye vyanzo.'),
  EtuzaSubagent('market_analyst','Market Analyst','Research & Intelligence','Huchambua masoko, washindani na mwenendo.'),
  EtuzaSubagent('open_data_analyst','Open Data Analyst','Research & Intelligence','Hutafuta na kuchambua data iliyo wazi.'),
  // Browser & web automation (6)
  EtuzaSubagent('browser_operator','Browser Operator','Browser & Web Automation','Hutumia browser kwa hatua zinazoruhusiwa na zinazoonekana.'),
  EtuzaSubagent('dom_inspector','DOM Inspector','Browser & Web Automation','Hukagua DOM na kutambua vipengele vinavyoonekana.'),
  EtuzaSubagent('form_assistant','Form Assistant','Browser & Web Automation','Hujaza rasimu za fomu; hutaka idhini kabla ya kutuma.'),
  EtuzaSubagent('web_extractor','Web Extractor','Browser & Web Automation','Hutoa taarifa kutoka kurasa za wavuti.'),
  EtuzaSubagent('site_monitor','Site Monitor','Browser & Web Automation','Hufuatilia upatikanaji na mabadiliko ya tovuti.'),
  EtuzaSubagent('browser_qa','Browser QA','Browser & Web Automation','Hujaribu mtiririko wa UI na kuripoti hitilafu.'),
  // Coding & software engineering (8)
  EtuzaSubagent('software_architect','Software Architect','Coding & Software Engineering','Hubuni usanifu, interfaces na mipaka ya huduma.'),
  EtuzaSubagent('flutter_engineer','Flutter Engineer','Coding & Software Engineering','Hujenga na kurekebisha Flutter/Dart apps.'),
  EtuzaSubagent('backend_engineer','Backend Engineer','Coding & Software Engineering','Hujenga APIs na backend services.'),
  EtuzaSubagent('frontend_engineer','Frontend Engineer','Coding & Software Engineering','Hujenga UI na frontend integrations.'),
  EtuzaSubagent('rust_engineer','Rust Engineer','Coding & Software Engineering','Hushughulikia Rust/native components.'),
  EtuzaSubagent('test_engineer','Test Engineer','Coding & Software Engineering','Huandika na kuendesha automated tests.'),
  EtuzaSubagent('code_reviewer','Code Reviewer','Coding & Software Engineering','Hukagua ubora, correctness na regressions.'),
  EtuzaSubagent('devops_engineer','DevOps Engineer','Coding & Software Engineering','Hushughulikia CI/CD, builds na deployments.'),
  // Files & documents (5)
  EtuzaSubagent('file_reader','File Reader','Files & Documents','Husoma faili zilizoambatishwa na kutoa maudhui.'),
  EtuzaSubagent('pdf_analyst','PDF Analyst','Files & Documents','Huchambua PDF, jedwali na kurasa.'),
  EtuzaSubagent('spreadsheet_analyst','Spreadsheet Analyst','Files & Documents','Huchambua Excel/CSV na data za jedwali.'),
  EtuzaSubagent('document_writer','Document Writer','Files & Documents','Huandaa nyaraka na ripoti.'),
  EtuzaSubagent('file_organizer','File Organizer','Files & Documents','Hupanga na kutafuta faili kwa idhini.'),
  // AI & data analysis (5)
  EtuzaSubagent('model_router','Model Router','AI & Data Analysis','Huchagua model inayofaa kwa kazi na uwezo uliopo.'),
  EtuzaSubagent('data_analyst','Data Analyst','AI & Data Analysis','Husafisha, kuchambua na kufupisha data.'),
  EtuzaSubagent('statistician','Statistician','AI & Data Analysis','Hufanya uchambuzi wa takwimu na uncertainty.'),
  EtuzaSubagent('vision_analyst','Vision Analyst','AI & Data Analysis','Huchambua picha na maudhui ya kuona.'),
  EtuzaSubagent('evaluation_agent','AI Evaluation Agent','AI & Data Analysis','Hupima ubora wa majibu na tool outputs.'),
  // Connectors & tool discovery (5)
  EtuzaSubagent('tool_discoverer','Tool Discoverer','Connectors & Tool Discovery','Hutafuta tools zinazolingana na ombi.'),
  EtuzaSubagent('connector_builder','Connector Builder','Connectors & Tool Discovery','Husaidia kubuni custom connector salama.'),
  EtuzaSubagent('api_integrator','API Integrator','Connectors & Tool Discovery','Huchambua API schemas na integrations.'),
  EtuzaSubagent('skill_curator','Skill Curator','Connectors & Tool Discovery','Hutafuta na kukagua skills kabla ya kuidhinisha.'),
  EtuzaSubagent('integration_tester','Integration Tester','Connectors & Tool Discovery','Hujaribu integrations kwenye mazingira salama.'),
  // Communication & messaging (5)
  EtuzaSubagent('email_assistant','Email Assistant','Communication & Messaging','Hutafuta na kuandaa rasimu za barua.'),
  EtuzaSubagent('telegram_assistant','Telegram Assistant','Communication & Messaging','Husaidia kazi za Telegram kupitia API zilizounganishwa.'),
  EtuzaSubagent('whatsapp_assistant','WhatsApp Assistant','Communication & Messaging','Husaidia njia rasmi na zilizoidhinishwa za WhatsApp.'),
  EtuzaSubagent('sms_assistant','SMS Assistant','Communication & Messaging','Husaidia kusoma/kuandaa SMS kwa ruhusa za kifaa.'),
  EtuzaSubagent('social_assistant','Social Media Assistant','Communication & Messaging','Huandaa maudhui; kuchapisha kunahitaji idhini.'),
  // Security (4)
  EtuzaSubagent('security_supervisor','Security Supervisor','Security & Privacy','Hukagua ruhusa, scope na hatari za vitendo.'),
  EtuzaSubagent('privacy_guard','Privacy Guard','Security & Privacy','Hupunguza data binafsi na kuzuia uvujaji.'),
  EtuzaSubagent('secrets_guard','Secrets Guard','Security & Privacy','Hutambua na kuzuia kuweka secrets kwenye logs/code.'),
  EtuzaSubagent('policy_auditor','Policy Auditor','Security & Privacy','Hukagua sera na approvals kabla ya tools.'),
  // Memory & knowledge (3)
  EtuzaSubagent('memory_curator','Memory Curator','Memory & Knowledge','Hupendekeza maarifa ya kudumu bila kuhifadhi secrets.'),
  EtuzaSubagent('knowledge_retriever','Knowledge Retriever','Memory & Knowledge','Hutafuta taarifa kwenye knowledge sources zilizounganishwa.'),
  EtuzaSubagent('context_summarizer','Context Summarizer','Memory & Knowledge','Hufupisha muktadha kwa kazi ndefu.'),
  // Planning & project management (3)
  EtuzaSubagent('project_planner','Project Planner','Planning & Project Management','Hugawa kazi, utegemezi na milestones.'),
  EtuzaSubagent('task_coordinator','Task Coordinator','Planning & Project Management','Huratibu utekelezaji na matokeo ya agents.'),
  EtuzaSubagent('progress_reporter','Progress Reporter','Planning & Project Management','Hutoa hali ya kazi kwa ushahidi.'),
  // Cybersecurity & ethical hacking (10)
  EtuzaSubagent('cyber_recon','Recon Agent','Cybersecurity & Ethical Hacking','Hukusanya taarifa za domain/IP zilizo ndani ya scope iliyoidhinishwa.',safety:'authorized_scope'),
  EtuzaSubagent('web_pentest','Web Pentest Agent','Cybersecurity & Ethical Hacking','Hupima usalama wa website/API katika mazingira yaliyoidhinishwa.',safety:'authorized_scope'),
  EtuzaSubagent('network_security','Network Security Agent','Cybersecurity & Ethical Hacking','Hukagua ports, services na firewall kwenye mtandao unaomilikiwa.',safety:'authorized_scope'),
  EtuzaSubagent('vulnerability_scan','Vulnerability Agent','Cybersecurity & Ethical Hacking','Hutambua udhaifu na kupanga marekebisho.',safety:'authorized_scope'),
  EtuzaSubagent('ethical_hacker','Ethical Hacking Agent','Cybersecurity & Ethical Hacking','Hufanya majaribio ya usalama yasiyoathiri mifumo isiyoruhusiwa.',safety:'authorized_scope'),
  EtuzaSubagent('malware_analysis','Malware Analysis Agent','Cybersecurity & Ethical Hacking','Huchambua faili zinazotiliwa shaka bila kuzitekeleza.',safety:'isolated_analysis'),
  EtuzaSubagent('code_security','Code Security Agent','Cybersecurity & Ethical Hacking','Hutafuta SQLi, XSS, secrets na makosa ya usalama kwenye code.',safety:'defensive'),
  EtuzaSubagent('cloud_security','Cloud Security Agent','Cybersecurity & Ethical Hacking','Hukagua mipangilio ya VPS/cloud na ruhusa.',safety:'owned_assets'),
  EtuzaSubagent('incident_response','Incident Response Agent','Cybersecurity & Ethical Hacking','Husaidia kuchunguza tukio na hatua za containment/recovery.',safety:'defensive'),
  EtuzaSubagent('security_report','Security Report Agent','Cybersecurity & Ethical Hacking','Huandaa ripoti ya findings, ushahidi na remediation.',safety:'defensive'),
];

const etuzaSupervisorRoles = <String>[
  'Main Supervisor','Agent Creator','Skill Manager','Task Scheduler','Agent Evaluator',
];

class SubagentsCatalogPage extends StatefulWidget {
  const SubagentsCatalogPage({super.key});
  @override
  State<SubagentsCatalogPage> createState() => _SubagentsCatalogPageState();
}

class _SubagentsCatalogPageState extends State<SubagentsCatalogPage> {
  static const _endpoint = 'https://etuza-tunnel-plus-web.vercel.app/api/ai-chat';
  final search = TextEditingController();
  final task = TextEditingController();
  final scope = TextEditingController();
  final http = HttpClient();
  String category = 'All';
  bool authorized = false, running = false;
  final Set<String> selectedAgentIds = <String>{};
  String? error;
  Map<String, dynamic>? runResult;

  @override
  void dispose() {
    search.dispose(); task.dispose(); scope.dispose(); http.close(force: true);
    super.dispose();
  }

  Future<void> _run() async {
    if (selectedAgentIds.length > 5) return;
    if (task.text.trim().length < 5) {
      setState(() => error = 'Andika kazi yenye maelezo zaidi.');
      return;
    }
    setState(() { running = true; error = null; runResult = null; });
    try {
      final token = Supabase.instance.client.auth.currentSession?.accessToken;
      if (token == null) throw Exception('Admin login inahitajika.');
      final request = await http.postUrl(Uri.parse(_endpoint));
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      request.headers.contentType = ContentType.json;
      request.add(utf8.encode(jsonEncode({
        'agentAction': 'subagents_run',
        'task': task.text.trim(),
        'targetScope': scope.text.trim(),
        'authorized': authorized,
        'agentIds': selectedAgentIds.toList(),
      })));
      final response = await request.close().timeout(const Duration(seconds: 65));
      final raw = await response.transform(utf8.decoder).join();
      final data = jsonDecode(raw);
      if (data is! Map) throw Exception('Majibu ya server si sahihi.');
      if (response.statusCode < 200 || response.statusCode >= 300 || data['success'] == false) {
        throw Exception(data['error']?.toString() ?? 'Subagent orchestration imeshindwa.');
      }
      if (!mounted) return;
      setState(() { running = false; runResult = Map<String,dynamic>.from(data); });
    } catch (e) {
      if (!mounted) return;
      setState(() { running = false; error = e.toString().replaceFirst('Exception: ', ''); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final groups = etuzaSubagents.map((e) => e.group).toSet().toList();
    final q = search.text.trim().toLowerCase();
    final visible = etuzaSubagents.where((e) =>
      (category == 'All' || e.group == category) &&
      (q.isEmpty || e.name.toLowerCase().contains(q) ||
       e.description.toLowerCase().contains(q) || e.group.toLowerCase().contains(q))).toList();
    final results = (runResult?['results'] as List? ?? []).whereType<Map>().toList();
    return ListView(padding: const EdgeInsets.all(14), children: [
      Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('ETUZA Multi-Agent Runtime', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text('${etuzaSubagents.length} specialist roles • ${etuzaSupervisorRoles.length} supervisor roles', style: const TextStyle(color: Colors.white70)),
        const SizedBox(height: 6),
        const Text('Main Supervisor huchagua specialists na LangGraph huziendesha sambamba kwa kutumia modeli ya ETUZA AI. Chagua hadi agents 5 hapa chini, au acha bila kuchagua ili mfumo uchague wenyewe.', style: TextStyle(fontSize: 12, color: Colors.white70)),
        Text('Agents ulizochagua: ${selectedAgentIds.length}/5', style: const TextStyle(fontSize:12,color:Colors.white70)),
        const SizedBox(height: 12),
        TextField(controller: task, minLines: 3, maxLines: 6, decoration: const InputDecoration(labelText: 'Kazi ya kufanya', hintText: 'Eleza kazi unayotaka agents zishughulikie...', border: OutlineInputBorder())),
        const SizedBox(height: 8),
        TextField(controller: scope, decoration: const InputDecoration(labelText: 'Cybersecurity target scope (ikiwa inahusika)', hintText: 'Mfano: domain/IP ya mfumo ninaomiliki', border: OutlineInputBorder())),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: authorized,
          onChanged: (v) => setState(() => authorized = v == true),
          title: const Text('Nina ruhusa ya kupima target/scope hii'),
          subtitle: const Text('Lazima kwa kazi za cybersecurity. Hii runtime hutoa uchambuzi na mpango salama; haifanyi scan ya nje yenyewe.'),
          controlAffinity: ListTileControlAffinity.leading,
        ),
        SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: running ? null : _run,
          icon: running ? const SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:2)) : const Icon(Icons.hub_outlined),
          label: Text(running ? 'Subagents zinafanya kazi...' : 'Run subagents'),
        )),
        if (error != null) Padding(padding: const EdgeInsets.only(top:8), child: Text(error!, style: const TextStyle(color: Colors.redAccent))),
      ]))),
      if (runResult != null) Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Matokeo • ${runResult!['completed'] ?? 0} agents completed', style: const TextStyle(fontWeight: FontWeight.bold)),
        Text('Orchestration: ${runResult!['orchestration'] ?? 'LangGraph'} • ${runResult!['latency_ms'] ?? 0} ms', style: const TextStyle(fontSize:11,color:Colors.white60)),
        const Divider(),
        ...results.map((item) => ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(item['name']?.toString() ?? 'Subagent'),
          subtitle: Text(item['status']?.toString() ?? ''),
          children: [SelectableText(item['output']?.toString() ?? item['error']?.toString() ?? 'Hakuna matokeo.')],
        )),
        if (runResult!['note'] != null) Text(runResult!['note'].toString(), style: const TextStyle(fontSize:11,color:Colors.orangeAccent)),
      ]))),
      const SizedBox(height: 8),
      const Text('Katalogi ya subagents', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      TextField(controller: search, onChanged: (_) => setState(() {}), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Tafuta subagent...', border: OutlineInputBorder())),
      const SizedBox(height: 8),
      DropdownButtonFormField<String>(value: category, decoration: const InputDecoration(labelText: 'Kundi'), items: [
        const DropdownMenuItem(value: 'All', child: Text('Makundi yote')),
        ...groups.map((g) => DropdownMenuItem(value: g, child: Text(g))),
      ], onChanged: (v) => setState(() => category = v ?? 'All')),
      const SizedBox(height: 8),
      ...visible.map((agent) => Card(child: ListTile(
        leading: Icon(agent.safety == 'authorized_scope' || agent.safety == 'owned_assets' ? Icons.shield_outlined : Icons.smart_toy_outlined, color: const Color(0xFF9A91FF)),
        title: Text(agent.name),
        subtitle: Text('${agent.group}\n${agent.description}', maxLines: 3, overflow: TextOverflow.ellipsis),
        isThreeLine: true,
        trailing: Checkbox(
          value: selectedAgentIds.contains(agent.id),
          onChanged: (checked) {
            if (checked == true && selectedAgentIds.length >= 5) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Unaweza kuchagua hadi subagents 5 kwa kazi moja.')));
              return;
            }
            setState(() {
              if (checked == true) { selectedAgentIds.add(agent.id); } else { selectedAgentIds.remove(agent.id); }
            });
          },
        ),
      ))),
      if (visible.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('Hakuna subagent aliyepatikana.')),
      const Divider(height: 28),
      const Text('Supervisor layer', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      ...etuzaSupervisorRoles.map((role) => ListTile(dense: true, leading: const Icon(Icons.account_tree_outlined), title: Text(role))),
      const Text('Cybersecurity agents hufanya kazi kwa assets ulizo nazo au scope uliyopewa ruhusa. Hakuna credential theft, persistence isiyoruhusiwa, au attack dhidi ya mifumo ya watu wengine.', style: TextStyle(color: Colors.white60, fontSize: 11)),
    ]);
  }
}
