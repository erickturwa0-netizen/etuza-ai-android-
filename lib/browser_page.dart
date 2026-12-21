import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

class BrowserPage extends StatefulWidget {
  const BrowserPage({super.key, required this.onAskAi});
  final Future<String> Function(String pageText) onAskAi;

  @override
  State<BrowserPage> createState() => _BrowserPageState();
}

class _BrowserPageState extends State<BrowserPage> {
  late final WebViewController controller;
  final address = TextEditingController();
  bool loading = true;
  int progress = 0;
  String? pageError;
  bool askingAi = false;
  String? aiReply;

  @override
  void initState() {
    super.initState();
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
          if (mounted) setState(() { address.text = url; loading = false; progress = 100; });
        },
        onWebResourceError: (error) {
          if (error.isForMainFrame == true && mounted) {
            setState(() { pageError = error.description; loading = false; });
          }
        },
      ))
      ..loadRequest(Uri.parse('https://www.google.com'));
  }

  @override
  void dispose() {
    address.dispose();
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
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: askingAi ? null : () async { await askAi(); if (mounted && aiReply != null) showAiReply(); },
              icon: askingAi ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_awesome),
              label: Text(askingAi ? 'ETUZA AI inasoma ukurasa...' : 'Uliza ETUZA AI kuhusu ukurasa huu'),
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF5148C9), minimumSize: const Size.fromHeight(48)),
            ),
          ),
        ),
      ),
    ]),
  );
}
