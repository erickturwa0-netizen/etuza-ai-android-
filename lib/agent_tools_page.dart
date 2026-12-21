// ignore_for_file: deprecated_member_use, prefer_conditional_assignment, prefer_interpolation_to_compose_strings

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

const agentToolsEndpoint =
    'https://etuza-tunnel-plus-web-etuzakis-projects.vercel.app/api/ai-chat';

class AgentToolsPage extends StatefulWidget {
  const AgentToolsPage({
    super.key,
    this.initialQuery = '',
    this.initialToolkit,
  });

  final String initialQuery;
  final String? initialToolkit;

  @override
  State<AgentToolsPage> createState() => _AgentToolsPageState();
}

class _AgentToolsPageState extends State<AgentToolsPage> {
  late final TextEditingController queryController;
  late final TextEditingController argumentsController;
  String? sessionId;
  String? metaSessionId;
  String? error;
  String? notice;
  String? selectedSlug;
  String? selectedDescription;
  String? selectedToolkit;
  String? selectedSchema;
  dynamic searchPayload;
  String? executionOutput;
  List<Map<String, dynamic>> tools = [];
  bool creatingSession = true;
  bool searching = false;
  bool connecting = false;
  bool executing = false;
  bool loadingSchema = false;

  @override
  void initState() {
    super.initState();
    queryController = TextEditingController(text: widget.initialQuery);
    argumentsController = TextEditingController(text: '{}');
    _createSession();
  }

  @override
  void dispose() {
    queryController.dispose();
    argumentsController.dispose();
    super.dispose();
  }

  Future<String> _accessToken() async {
    final auth = Supabase.instance.client.auth;
    var current = auth.currentSession;
    if (current == null) {
      current = (await auth.signInAnonymously()).session;
    }
    if (current == null) {
      throw Exception('ETUZA AI imeshindwa kuanzisha session salama.');
    }
    return current.accessToken;
  }

  Future<Map<String, dynamic>> _request(
    String action, {
    Map<String, dynamic> values = const {},
  }) async {
    final token = await _accessToken();
    final client = HttpClient();
    try {
      final request = await client.postUrl(Uri.parse(agentToolsEndpoint));
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer ' + token);
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.write(jsonEncode({'agentAction': action, ...values}));
      final response = await request.close().timeout(const Duration(seconds: 45));
      final body = await response.transform(utf8.decoder).join();
      dynamic decoded;
      try {
        decoded = jsonDecode(body);
      } catch (_) {
        throw Exception('Server imerudisha majibu yasiyoeleweka: ' +
            response.statusCode.toString());
      }
      if (decoded is! Map) {
        throw Exception('Majibu ya server hayako katika muundo unaotarajiwa.');
      }
      final result = Map<String, dynamic>.from(decoded);
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          result['success'] == false) {
        throw Exception(result['error']?.toString() ??
            'Ombi limeshindwa: ' + response.statusCode.toString());
      }
      return result;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _createSession() async {
    try {
      final result = await _request('create_session');
      final id = result['sessionId']?.toString();
      if (id == null || id.isEmpty) {
        throw Exception('Composio haikurudisha session ID.');
      }
      if (!mounted) return;
      setState(() {
        sessionId = id;
        creatingSession = false;
      });
      if (widget.initialQuery.trim().isNotEmpty) {
        await _search();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        creatingSession = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  String _toolSlug(Map<String, dynamic> tool) =>
      (tool['tool_slug'] ?? tool['slug'] ?? tool['toolSlug'] ?? '')
          .toString()
          .toUpperCase();

  String _toolName(Map<String, dynamic> tool) =>
      (tool['name'] ?? tool['display_name'] ?? _toolSlug(tool)).toString();

  String _toolDescription(Map<String, dynamic> tool) =>
      (tool['description'] ?? tool['summary'] ?? '').toString();

  String _toolkitSlug(Map<String, dynamic> tool) {
    final raw = tool['toolkit_slug'] ?? tool['toolkitSlug'] ?? tool['toolkit'];
    if (raw is Map) {
      return (raw['slug'] ?? raw['name'] ?? '').toString().toLowerCase();
    }
    if (raw is String && raw.isNotEmpty) return raw.toLowerCase();
    final slug = _toolSlug(tool);
    return slug.contains('_') ? slug.split('_').first.toLowerCase() : '';
  }

  String _schema(Map<String, dynamic> tool) {
    final value = tool['input_parameters'] ??
        tool['inputParameters'] ??
        tool['parameters'] ??
        tool['input_schema'] ??
        tool['inputSchema'] ??
        tool['schema'];
    if (value == null) return 'Input schema haijaonyeshwa na matokeo.';
    try {
      return const JsonEncoder.withIndent('  ').convert(value);
    } catch (_) {
      return value.toString();
    }
  }

  List<Map<String, dynamic>> _extractTools(dynamic source) {
    final found = <String, Map<String, dynamic>>{};

    void walk(dynamic value) {
      if (value is Map) {
        final map = Map<String, dynamic>.from(value);
        final slugValue =
            map['tool_slug'] ?? map['slug'] ?? map['toolSlug'];
        final hasToolDetails = map.containsKey('description') ||
            map.containsKey('input_parameters') ||
            map.containsKey('inputParameters') ||
            map.containsKey('parameters') ||
            map.containsKey('input_schema') ||
            map.containsKey('inputSchema');
        if (slugValue is String &&
            hasToolDetails &&
            RegExp(r'^[A-Za-z0-9_]{3,160}$').hasMatch(slugValue) &&
            slugValue.contains('_')) {
          found[slugValue.toUpperCase()] = map;
        }
        for (final nested in map.values) {
          walk(nested);
        }
      } else if (value is List) {
        for (final nested in value) {
          walk(nested);
        }
      }
    }

    walk(source);
    final list = found.values.toList();
    list.sort((a, b) => _toolSlug(a).compareTo(_toolSlug(b)));
    return list;
  }

  Future<void> _search() async {
    final query = queryController.text.trim();
    if (query.length < 3 || searching || creatingSession) return;
    final id = sessionId;
    if (id == null) {
      setState(() => error = 'Session haijaanza. Jaribu tena.');
      return;
    }
    setState(() {
      searching = true;
      error = null;
      notice = null;
      executionOutput = null;
      selectedSlug = null;
      tools = [];
    });
    try {
      final result = await _request('search', values: {
        'sessionId': id,
        'query': query,
      });
      final data = result['data'];
      final found = _extractTools(data);
      if (!mounted) return;
      setState(() {
        searchPayload = data;
        metaSessionId = result['metaSessionId']?.toString();
        tools = found;
        searching = false;
        notice = found.isEmpty
            ? 'Utafutaji umekamilika. Fungua majibu ya JSON kuona maelezo.'
            : 'Zana ' + found.length.toString() + ' zimepatikana.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        searching = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _searchPreset(String query) {
    queryController.text = query;
    queryController.selection =
        TextSelection.collapsed(offset: query.length);
    _search();
  }

  Future<void> _connectToolkit(String toolkit) async {
    final value = toolkit.trim().toLowerCase();
    final id = sessionId;
    if (value.isEmpty || connecting || id == null) return;
    setState(() {
      connecting = true;
      error = null;
      notice = null;
    });
    try {
      final result = await _request('connect', values: {
        'sessionId': id,
        'toolkit': value,
      });
      final uri = Uri.tryParse(result['redirectUrl']?.toString() ?? '');
      if (uri == null || uri.scheme != 'https') {
        throw Exception('Link ya kuunganisha si sahihi.');
      }
      if (!mounted) return;
      setState(() {
        connecting = false;
        notice = 'Fungua Composio umalizie kuunganisha ' + value + '.';
      });
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        setState(() => error = 'Imeshindikana kufungua link. Fungua tena kupitia kitufe.');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        connecting = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  dynamic _rawSchema(Map<String, dynamic> tool) =>
      tool['input_parameters'] ??
      tool['inputParameters'] ??
      tool['parameters'] ??
      tool['input_schema'] ??
      tool['inputSchema'] ??
      tool['schema'];

  Future<void> _loadToolSchema(String slug) async {
    final id = sessionId;
    if (id == null) return;
    setState(() {
      loadingSchema = true;
      selectedSchema = 'Inapata input schema kamili kutoka Composio...';
    });
    try {
      final result = await _request('schemas', values: {
        'sessionId': id,
        'metaSessionId': metaSessionId,
        'toolSlug': slug,
      });
      final data = result['data'];
      final schemas = data is Map ? data['tool_schemas'] : null;
      final schemaEntry = schemas is Map ? schemas[slug] : null;
      final inputSchema = schemaEntry is Map ? schemaEntry['input_schema'] : null;
      if (inputSchema == null) {
        throw Exception('Composio haikurudisha input schema kamili ya ' + slug + '.');
      }
      if (!mounted) return;
      setState(() {
        selectedSchema =
            const JsonEncoder.withIndent('  ').convert(inputSchema);
        tools = tools.map((item) {
          if (_toolSlug(item) != slug) return item;
          return {...item, 'input_schema': inputSchema};
        }).toList();
        loadingSchema = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loadingSchema = false;
        selectedSchema = null;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _selectTool(Map<String, dynamic> tool) async {
    final slug = _toolSlug(tool);
    final rawSchema = _rawSchema(tool);
    setState(() {
      selectedSlug = slug;
      selectedDescription = _toolDescription(tool);
      selectedToolkit = _toolkitSlug(tool);
      selectedSchema = rawSchema == null
          ? 'Input schema inahitaji kupakiwa...'
          : const JsonEncoder.withIndent('  ').convert(rawSchema);
      argumentsController.text = '{}';
      executionOutput = null;
    });
    if (rawSchema == null) await _loadToolSchema(slug);
  }

  Future<void> _executeSelected() async {
    final slug = selectedSlug;
    final id = sessionId;
    if (slug == null || id == null || executing || loadingSchema) return;
    if (selectedSchema == null) {
      setState(() => error = 'Input schema haijapatikana. Tafuta tool tena kabla ya kuendesha.');
      return;
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(argumentsController.text.trim().isEmpty
          ? '{}'
          : argumentsController.text);
    } catch (_) {
      setState(() => error = 'Arguments si JSON sahihi. Rekebisha kwanza.');
      return;
    }
    if (decoded is! Map) {
      setState(() => error = 'Arguments lazima iwe JSON object.');
      return;
    }

    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Thibitisha tool call'),
        content: Text(
          'ETUZA AI itaendesha ' +
              slug +
              ' kwenye akaunti uliyounganisha. Kagua arguments. '
                  'Kitendo kinaweza kutuma au kubadilisha taarifa.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Ghairi'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Nimeidhinisha'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;

    setState(() {
      executing = true;
      error = null;
      executionOutput = null;
    });
    try {
      final result = await _request('execute', values: {
        'sessionId': id,
        'toolSlug': slug,
        'metaSessionId': metaSessionId,
        'arguments': Map<String, dynamic>.from(decoded),
        'confirmed': true,
      });
      if (!mounted) return;
      setState(() {
        executing = false;
        executionOutput =
            const JsonEncoder.withIndent('  ').convert(result['data']);
        notice = 'Tool call imekamilika kwa mafanikio.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        executing = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = sessionId;
    return Scaffold(
      appBar: AppBar(
        title: const Text('ETUZA Tools',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF151B2B),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF303A54)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.hub_outlined,
                      color: Color(0xFF9A91FF), size: 25),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Tafuta tools kwa maelezo ya kazi. Katalogi ina zaidi ya 2,500 toolkits na maelfu ya actions; ETUZA hupakua zana zinazohitajika tu.',
                      style: TextStyle(
                          fontSize: 12, height: 1.4, color: Colors.white70),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: queryController,
                    minLines: 1,
                    maxLines: 3,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _search(),
                    decoration: InputDecoration(
                      hintText: 'Mfano: tuma ujumbe kwenye Telegram',
                      filled: true,
                      fillColor: const Color(0xFF151B2B),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: searching || creatingSession ? null : _search,
                  icon: searching
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.search),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.travel_explore, size: 17),
                  label: const Text('Website Search'),
                  onPressed: creatingSession
                      ? null
                      : () => _searchPreset(
                            'Search the public web for the latest information about the user query. Return relevant pages with title, URL, snippets and dates. Discover suitable web-search actions from Exa, Tavily, Firecrawl, SerpAPI or another available search provider.'),
                ),
                ActionChip(
                  avatar: const Icon(Icons.newspaper_outlined, size: 17),
                  label: const Text('News Search'),
                  onPressed: creatingSession
                      ? null
                      : () => _searchPreset(
                            'Search recent news articles for the user query. Return headlines, sources, publication dates and URLs. Find an available news-search action from the connected tool catalog.'),
                ),
                ActionChip(
                  avatar: const Icon(Icons.language, size: 17),
                  label: const Text('Scrape Website'),
                  onPressed: creatingSession
                      ? null
                      : () => _searchPreset(
                            'Find tools to scrape a public website URL and extract readable content, metadata and links. Prefer a suitable Firecrawl or Apify action when available.'),
                ),
                ActionChip(
                  avatar: const Icon(Icons.manage_search, size: 17),
                  label: const Text('Deep Research'),
                  onPressed: creatingSession
                      ? null
                      : () => _searchPreset(
                            'Find web research tools that can search, retrieve webpage contents and produce cited research results. Look for Exa search and get-contents actions or equivalent available tools.'),
                ),
              ],
            ),
          ),
          if (creatingSession) const LinearProgressIndicator(minHeight: 2),
          if (error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF3B2027),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(error!,
                    style: const TextStyle(
                        color: Colors.orangeAccent, fontSize: 12)),
              ),
            ),
          if (notice != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(notice!,
                    style: const TextStyle(
                        color: Colors.lightBlueAccent, fontSize: 12)),
              ),
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 20),
              children: [
                if (tools.isNotEmpty) ...[
                  Text('Zana zilizopatikana (' +
                      tools.length.toString() +
                      ')',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  ...tools.map((tool) {
                    final slug = _toolSlug(tool);
                    final selected = selectedSlug == slug;
                    return Card(
                      color: selected
                          ? const Color(0xFF232044)
                          : const Color(0xFF151B2B),
                      child: ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: Color(0xFF29264F),
                          child: Icon(Icons.build_outlined,
                              color: Color(0xFFB7B0FF)),
                        ),
                        title: Text(_toolName(tool),
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          slug + '\n' + _toolDescription(tool),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11,
                              height: 1.35,
                              color: Colors.white60),
                        ),
                        isThreeLine: true,
                        trailing: Icon(selected
                            ? Icons.check_circle
                            : Icons.chevron_right),
                        onTap: () => _selectTool(tool),
                      ),
                    );
                  }),
                ],
                if (selectedSlug != null) ...[
                  const SizedBox(height: 16),
                  Text(selectedSlug!,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold)),
                  if ((selectedDescription ?? '').isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 5, bottom: 8),
                      child: Text(selectedDescription!,
                          style: const TextStyle(
                              color: Colors.white60, fontSize: 12)),
                    ),
                  if ((selectedSchema ?? '').isNotEmpty)
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('Input schema',
                          style: TextStyle(fontSize: 13)),
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                              color: const Color(0xFF101626),
                              borderRadius: BorderRadius.circular(10)),
                          child: SelectableText(selectedSchema!,
                              style: const TextStyle(
                                  fontSize: 11, height: 1.35)),
                        ),
                      ],
                    ),
                  TextField(
                    controller: argumentsController,
                    minLines: 4,
                    maxLines: 10,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: const TextStyle(
                        fontFamily: 'monospace', fontSize: 12),
                    decoration: InputDecoration(
                      labelText: 'Arguments (JSON)',
                      hintText: '{"chat_id": "...", "text": "..."}',
                      filled: true,
                      fillColor: const Color(0xFF151B2B),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: connecting ||
                                  (selectedToolkit ?? '').isEmpty
                              ? null
                              : () => _connectToolkit(selectedToolkit!),
                          icon: const Icon(Icons.link),
                          label: Text('Unganisha ' +
                              (selectedToolkit ?? 'app')),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: executing ? null : _executeSelected,
                          icon: executing
                              ? const SizedBox(
                                  width: 17,
                                  height: 17,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2))
                              : const Icon(Icons.play_arrow),
                          label: Text(
                              executing ? 'Inatekeleza...' : 'Run tool'),
                        ),
                      ),
                    ],
                  ),
                ],
                if (executionOutput != null) ...[
                  const SizedBox(height: 16),
                  const Text('Matokeo',
                      style: TextStyle(
                          fontSize: 15, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 7),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        color: const Color(0xFF111827),
                        borderRadius: BorderRadius.circular(12)),
                    child: SelectableText(executionOutput!,
                        style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            height: 1.4)),
                  ),
                ],
                if (searchPayload != null && tools.isEmpty)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Majibu ya utafutaji (JSON)'),
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                            color: const Color(0xFF111827),
                            borderRadius: BorderRadius.circular(12)),
                        child: SelectableText(
                          const JsonEncoder.withIndent('  ')
                              .convert(searchPayload),
                          style: const TextStyle(
                              fontFamily: 'monospace', fontSize: 10),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 12),
                const Text(
                  'Usalama: kila tool call inahitaji uthibitisho wako. Tool inaweza kutuma au kubadilisha taarifa kwa kutumia ruhusa za akaunti uliyounganisha.',
                  style: TextStyle(
                      color: Colors.white54, fontSize: 11, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
