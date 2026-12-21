// ignore_for_file: deprecated_member_use, prefer_conditional_assignment

import 'dart:convert';
import 'dart:ffi' hide Size;
import 'dart:isolate';
import 'package:ffi/ffi.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'profile_page.dart';
import 'browser_page.dart';
import 'update_service.dart';
import 'connectors_page.dart';
import 'agent_studio_page.dart';

const supabaseUrl = 'https://vfdiuratrukfsubwldaq.supabase.co';
const supabaseKey = 'sb_publishable_t_cOZ0Z0Z9QlIRQF-2YaLA_xJvLHxc8';
const aiGateway = 'https://etuza-tunnel-plus-web-etuzakis-projects.vercel.app/api/ai-chat';

typedef NativeChat = Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>);
typedef DartChat = Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>);
typedef NativeFree = Void Function(Pointer<Utf8>);
typedef DartFree = void Function(Pointer<Utf8>);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseKey);
  final auth = Supabase.instance.client.auth;
  if (auth.currentSession == null) await auth.signInAnonymously();
  runApp(const EtuzaAiApp());
}

class RustAi {
  static Future<Map<String, dynamic>> send(String token, String prompt, String model) {
    return Isolate.run(() {
      final lib = DynamicLibrary.open('libetuza_ai_core.so');
      final call = lib.lookupFunction<NativeChat, DartChat>('etuza_ai_chat');
      final free = lib.lookupFunction<NativeFree, DartFree>('etuza_ai_free');
      final a = aiGateway.toNativeUtf8(), b = token.toNativeUtf8(), c = prompt.toNativeUtf8(), d = model.toNativeUtf8();
      try {
        final result = call(a, b, c, d);
        final decoded = jsonDecode(result.toDartString()) as Map<String, dynamic>;
        free(result);
        return decoded;
      } finally { calloc.free(a); calloc.free(b); calloc.free(c); calloc.free(d); }
    });
  }
}

class EtuzaAiApp extends StatelessWidget {
  const EtuzaAiApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false, title: 'ETUZA AI',
    theme: ThemeData(useMaterial3: true, brightness: Brightness.dark, scaffoldBackgroundColor: const Color(0xFF090D18), colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF6C63FF), brightness: Brightness.dark)),
    home: const ChatPage(),
  );
}

class ChatMessage {
  ChatMessage(this.text, this.fromUser);
  final String text;
  final bool fromUser;
}

class ChatPage extends StatefulWidget {
  const ChatPage({super.key});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final input = TextEditingController();
  final scroll = ScrollController();
  final messages = <ChatMessage>[];
  List<String> models = const ['google/gemma-4-26b-a4b-it','gen-ai','nvidia/nemotron-3.5-super-vl','nvidia/nemotron-3-nano-omni-30b-a3b-reasoning','openrouter','meta/muse-ember-1.1','nvidia/nemotron-3.5-lightning','nvidia/nemotron-3-ultra-550b-a55b'];
  String selectedModel = 'google/gemma-4-26b-a4b-it';
  bool busy = false;
  String? loadError;

  @override
  void initState() { super.initState(); loadSettings(); WidgetsBinding.instance.addPostFrameCallback((_) => _checkRequiredUpdate()); }

  Future<void> _checkRequiredUpdate() async {
    try {
      final update = await EtuzaUpdateService.checkLatest();
      if (!mounted || update == null || !update.isRequired) return;
      await EtuzaUpdateDialog.show(context, update);
    } catch (_) {
      // Keep the app available when GitHub cannot be reached; the mandatory gate applies once an update is confirmed.
    }
  }

  Future<void> loadSettings() async {
    try {
      final row = await Supabase.instance.client.from('ai_settings').select('enabled,default_model,enabled_models').eq('id', 1).single();
      if (row['enabled'] != true) throw Exception('ETUZA AI imezimwa kwa muda.');
      final fetched = (row['enabled_models'] as List).whereType<String>().toList();
      if (!mounted) return;
      setState(() {
        if (fetched.isNotEmpty) models = fetched;
        final preferred = row['default_model'] as String?;
        selectedModel = models.contains(preferred) ? preferred! : models.first;
      });
    } catch (e) { if (mounted) setState(() => loadError = 'Imeshindikana kupakia mipangilio ya AI: $e'); }
  }


  Future<String> _askBrowserAi(String pageText) async {
    var session = Supabase.instance.client.auth.currentSession;
    if (session == null) session = (await Supabase.instance.client.auth.signInAnonymously()).session;
    if (session == null) throw Exception('Imeshindikana kuanzisha session.');
    final prompt = 'Soma ukurasa huu wa tovuti na ujibu ombi la mtumiaji kwa kutumia taarifa zilizo ndani yake. Taja kama taarifa haipo.\n\nMAUDHUI YA UKURASA:\n${pageText.substring(0, pageText.length > 12000 ? 12000 : pageText.length)}';
    final result = await RustAi.send(session.accessToken, prompt, selectedModel);
    if (result['success'] != true) throw Exception(result['error'] ?? 'AI haijajibu.');
    return result['reply']?.toString() ?? '';
  }

  Future<void> send() async {
    final prompt = input.text.trim();
    if (prompt.isEmpty || busy) return;
    input.clear();
    setState(() { busy = true; loadError = null; messages.add(ChatMessage(prompt, true)); });
    try {
      var session = Supabase.instance.client.auth.currentSession;
      if (session == null) session = (await Supabase.instance.client.auth.signInAnonymously()).session;
      if (session == null) throw Exception('Imeshindikana kuanzisha session.');
      final result = await RustAi.send(session.accessToken, prompt, selectedModel);
      if (result['success'] != true) throw Exception(result['error'] ?? result['code'] ?? 'AI haijajibu.');
      if (mounted) setState(() => messages.add(ChatMessage(result['reply']?.toString() ?? '', false)));
    } catch (e) {
      if (mounted) setState(() => messages.add(ChatMessage('Samahani, hitilafu imetokea: $e', false)));
    } finally {
      if (mounted) {
        setState(() => busy = false);
        WidgetsBinding.instance.addPostFrameCallback((_) { if (scroll.hasClients) scroll.animateTo(scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut); });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Row(children: [Icon(Icons.auto_awesome, color: Color(0xFF9A91FF)), SizedBox(width: 10), Text('ETUZA AI', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.2))]),
      actions: [IconButton(tooltip: 'Browser', onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => BrowserPage(onAskAi: _askBrowserAi))), icon: const Icon(Icons.language)), IconButton(tooltip: 'Connectors', onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ConnectorsPage())), icon: const Icon(Icons.hub_outlined)), IconButton(tooltip: 'Agent Studio', onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AgentStudioPage())), icon: const Icon(Icons.psychology_outlined)), IconButton(tooltip: 'Profile', onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EtuzaProfilePage())), icon: const Icon(Icons.account_circle_outlined)), IconButton(tooltip: 'Mazungumzo mapya', onPressed: () => setState(messages.clear), icon: const Icon(Icons.add_comment_outlined))],
    ),
    body: Column(children: [
      Container(margin: const EdgeInsets.fromLTRB(14, 4, 14, 12), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), decoration: BoxDecoration(color: const Color(0xFF151B2B), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF282F45))), child: Row(children: [const Icon(Icons.tune, size: 18, color: Colors.white60), const SizedBox(width: 10), const Text('Modeli', style: TextStyle(color: Colors.white70)), const Spacer(), DropdownButtonHideUnderline(child: DropdownButton<String>(value: models.contains(selectedModel) ? selectedModel : models.first, dropdownColor: const Color(0xFF151B2B), items: models.map((m) => DropdownMenuItem(value: m, child: SizedBox(width: 205, child: Text(m, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12))))).toList(), onChanged: busy ? null : (v) { if (v != null) setState(() => selectedModel = v); }))])),
      if (loadError != null) Padding(padding: const EdgeInsets.all(10), child: Text(loadError!, style: const TextStyle(color: Colors.orangeAccent))),
      Expanded(child: messages.isEmpty
        ? Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [Container(width: 76, height: 76, decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF7068FF), Color(0xFF19B6C9)]), borderRadius: BorderRadius.circular(24)), child: const Icon(Icons.auto_awesome, size: 38, color: Colors.white)), const SizedBox(height: 22), const Text('Karibu ETUZA AI', style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold)), const SizedBox(height: 8), const Text('Uliza swali lolote. Nipo tayari kukusaidia.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white60))])))
        : ListView.builder(controller: scroll, padding: const EdgeInsets.fromLTRB(14, 4, 14, 16), itemCount: messages.length + (busy ? 1 : 0), itemBuilder: (context, i) {
            if (i == messages.length) return const Padding(padding: EdgeInsets.all(12), child: Align(alignment: Alignment.centerLeft, child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))));
            final m = messages[i];
            return Align(alignment: m.fromUser ? Alignment.centerRight : Alignment.centerLeft, child: Container(constraints: const BoxConstraints(maxWidth: 330), margin: const EdgeInsets.symmetric(vertical: 6), padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: m.fromUser ? const Color(0xFF5148C9) : const Color(0xFF171F30), borderRadius: BorderRadius.circular(18)), child: GestureDetector(onLongPress: () => Clipboard.setData(ClipboardData(text: m.text)), child: SelectableText(m.text, style: const TextStyle(fontSize: 15, height: 1.45)))));
          })),
      SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 12), child: Row(children: [Expanded(child: TextField(controller: input, minLines: 1, maxLines: 5, textInputAction: TextInputAction.send, onSubmitted: (_) => send(), decoration: InputDecoration(hintText: 'Andika ujumbe wako...', filled: true, fillColor: const Color(0xFF151B2B), border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none), contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13)))), const SizedBox(width: 8), IconButton.filled(onPressed: busy ? null : send, icon: const Icon(Icons.arrow_upward_rounded), style: IconButton.styleFrom(backgroundColor: const Color(0xFF655BEE), minimumSize: const Size(50, 50))) ]))),
    ]),
  );
}
