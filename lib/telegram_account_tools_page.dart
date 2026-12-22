// ignore_for_file: deprecated_member_use, prefer_interpolation_to_compose_strings

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _telegramAuthEndpoint =
    'https://etuza-tunnel-plus-web-etuzakis-projects.vercel.app/api/telegram-auth';

class TelegramAccountToolsPage extends StatefulWidget {
  const TelegramAccountToolsPage({super.key});

  @override
  State<TelegramAccountToolsPage> createState() =>
      _TelegramAccountToolsPageState();
}

class _TelegramAccountToolsPageState extends State<TelegramAccountToolsPage> {
  final messageController = TextEditingController();
  final scrollController = ScrollController();

  List<Map<String, dynamic>> dialogs = [];
  List<Map<String, dynamic>> messages = [];
  String? selectedPeer;
  String? selectedTitle;
  String? error;
  bool loadingDialogs = false;
  bool loadingMessages = false;
  bool sending = false;

  @override
  void initState() {
    super.initState();
    _loadDialogs();
  }

  @override
  void dispose() {
    messageController.dispose();
    scrollController.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _request(
    String action, {
    Map<String, dynamic> values = const {},
  }) async {
    final auth = Supabase.instance.client.auth;
    var session = auth.currentSession;
    if (session == null) {
      session = (await auth.signInAnonymously()).session;
    }
    if (session == null) {
      throw Exception('Guest session haipatikani. Fungua upya ETUZA AI kisha ujaribu tena.');
    }
    final client = HttpClient();
    try {
      final request = await client.postUrl(Uri.parse(_telegramAuthEndpoint));
      request.headers.set(
          HttpHeaders.authorizationHeader, 'Bearer ' + session.accessToken);
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      request.write(jsonEncode({'action': action, ...values}));
      final response =
          await request.close().timeout(const Duration(seconds: 45));
      final raw = await response.transform(utf8.decoder).join();
      dynamic decoded;
      try {
        decoded = jsonDecode(raw);
      } catch (_) {
        throw Exception('Telegram server imerudisha majibu yasiyoeleweka.');
      }
      if (decoded is! Map) {
        throw Exception('Majibu ya Telegram server si sahihi.');
      }
      final result = Map<String, dynamic>.from(decoded);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(result['error']?.toString() ??
            'Telegram request imeshindwa (' +
                response.statusCode.toString() +
                ').');
      }
      return result;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _loadDialogs() async {
    if (loadingDialogs) return;
    setState(() {
      loadingDialogs = true;
      error = null;
    });
    try {
      final result = await _request('listDialogs', values: {'limit': 60});
      final raw = result['dialogs'];
      final values = raw is List
          ? raw.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        dialogs = values;
        loadingDialogs = false;
      });
      if (selectedPeer != null &&
          !dialogs.any((dialog) => dialog['peer']?.toString() == selectedPeer)) {
        setState(() {
          selectedPeer = null;
          selectedTitle = null;
          messages = [];
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loadingDialogs = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _openDialog(Map<String, dynamic> dialog) async {
    final peer = dialog['peer']?.toString() ?? '';
    if (peer.isEmpty) return;
    setState(() {
      selectedPeer = peer;
      selectedTitle = dialog['title']?.toString() ?? peer;
      loadingMessages = true;
      messages = [];
      error = null;
    });
    await _loadMessages();
  }

  Future<void> _loadMessages() async {
    final peer = selectedPeer;
    if (peer == null || loadingMessages) return;
    setState(() {
      loadingMessages = true;
      error = null;
    });
    try {
      final result = await _request('getMessages', values: {
        'peer': peer,
        'limit': 30,
      });
      final raw = result['messages'];
      final values = raw is List
          ? raw.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList()
          : <Map<String, dynamic>>[];
      values.sort((a, b) {
        final da = DateTime.tryParse(a['date']?.toString() ?? '');
        final db = DateTime.tryParse(b['date']?.toString() ?? '');
        if (da == null || db == null) return 0;
        return da.compareTo(db);
      });
      if (!mounted) return;
      setState(() {
        messages = values;
        loadingMessages = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scrollController.hasClients) {
          scrollController.animateTo(
            scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loadingMessages = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _sendMessage() async {
    final peer = selectedPeer;
    final message = messageController.text.trim();
    if (peer == null || message.isEmpty || sending) return;
    if (message.length > 4096) {
      setState(() => error = 'Ujumbe haupaswi kuzidi herufi 4096.');
      return;
    }
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Thibitisha kutuma Telegram'),
        content: Text(
          'Ujumbe huu utatumwa kwa ' +
              (selectedTitle ?? peer) +
              ' kupitia akaunti yako binafsi ya Telegram:\n\n' +
              message,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Ghairi'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Tuma ujumbe'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    setState(() {
      sending = true;
      error = null;
    });
    try {
      await _request('sendMessage', values: {
        'peer': peer,
        'message': message,
        'confirmed': true,
      });
      if (!mounted) return;
      messageController.clear();
      setState(() => sending = false);
      await _loadMessages();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        sending = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Telegram Account Tools'),
        actions: [
          IconButton(
            tooltip: 'Refresh chats',
            onPressed: loadingDialogs ? null : _loadDialogs,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: const Color(0xFF17263A),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              'Hizi ni chats za Telegram account yako binafsi. Soma ujumbe au tuma ujumbe baada ya kuthibitisha. ETUZA AI haihifadhi maudhui ya chat kwenye logs.',
              style: TextStyle(fontSize: 12, color: Colors.white70, height: 1.4),
            ),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Text(error!,
                  style: const TextStyle(
                      color: Colors.orangeAccent, fontSize: 12)),
            ),
          SizedBox(
            height: 174,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 4),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text('Chats',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      if (loadingDialogs)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: loadingDialogs && dialogs.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : dialogs.isEmpty
                          ? const Center(
                              child: Text('Hakuna chats zilizopatikana.'))
                          : ListView.builder(
                              scrollDirection: Axis.horizontal,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              itemCount: dialogs.length,
                              itemBuilder: (context, index) {
                                final dialog = dialogs[index];
                                final peer = dialog['peer']?.toString();
                                final selected = peer == selectedPeer;
                                return SizedBox(
                                  width: 155,
                                  child: Card(
                                    color: selected
                                        ? const Color(0xFF30305A)
                                        : const Color(0xFF151B2B),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () => _openDialog(dialog),
                                      child: Padding(
                                        padding: const EdgeInsets.all(10),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              dialog['isChannel'] == true
                                                  ? Icons.campaign_outlined
                                                  : dialog['isGroup'] == true
                                                      ? Icons.groups_outlined
                                                      : Icons.person_outline,
                                              color: const Color(0xFF87BDF5),
                                            ),
                                            const SizedBox(height: 7),
                                            Text(
                                              dialog['title']?.toString() ?? 'Chat',
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.bold),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              peer ?? '',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  color: Colors.white54,
                                                  fontSize: 10),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    selectedTitle ?? 'Chagua chat kusoma ujumbe',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh messages',
                  onPressed: selectedPeer == null || loadingMessages
                      ? null
                      : _loadMessages,
                  icon: const Icon(Icons.refresh, size: 20),
                ),
              ],
            ),
          ),
          Expanded(
            child: loadingMessages
                ? const Center(child: CircularProgressIndicator())
                : selectedPeer == null
                    ? const Center(
                        child: Text('Chagua chat ya Telegram hapo juu.'))
                    : messages.isEmpty
                        ? const Center(
                            child: Text('Hakuna ujumbe wa hivi karibuni.'))
                        : ListView.builder(
                            controller: scrollController,
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                            itemCount: messages.length,
                            itemBuilder: (context, index) {
                              final message = messages[index];
                              final outgoing = message['outgoing'] == true;
                              return Align(
                                alignment: outgoing
                                    ? Alignment.centerRight
                                    : Alignment.centerLeft,
                                child: Container(
                                  constraints:
                                      const BoxConstraints(maxWidth: 310),
                                  margin:
                                      const EdgeInsets.symmetric(vertical: 4),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: outgoing
                                        ? const Color(0xFF263B62)
                                        : const Color(0xFF1A2232),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        message['text']?.toString() ?? '',
                                        style: const TextStyle(
                                            fontSize: 12, height: 1.35),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        message['date']?.toString() ?? '',
                                        style: const TextStyle(
                                            color: Colors.white38,
                                            fontSize: 9),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: messageController,
                      minLines: 1,
                      maxLines: 4,
                      enabled: selectedPeer != null && !sending,
                      decoration: InputDecoration(
                        hintText: 'Andika ujumbe wa Telegram...',
                        filled: true,
                        fillColor: const Color(0xFF151B2B),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 13, vertical: 11),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: selectedPeer == null || sending
                        ? null
                        : _sendMessage,
                    icon: sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
