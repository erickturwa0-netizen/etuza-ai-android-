import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CommandRunnerPage extends StatefulWidget {
  const CommandRunnerPage({super.key, required this.endpoint, this.initialCommand});
  final String endpoint;
  final String? initialCommand;

  @override
  State<CommandRunnerPage> createState() => _CommandRunnerPageState();
}

class _CommandRunnerPageState extends State<CommandRunnerPage> {
  final _command = TextEditingController();
  final _http = HttpClient();
  bool _running = false;
  bool _allowNetwork = false;
  int? _exitCode;
  String _stdout = '';
  String _stderr = '';
  String? _error;
  int? _durationMs;

  @override
  void initState() {
    super.initState();
    _command.text = widget.initialCommand?.trim() ?? '';
  }

  @override
  void dispose() {
    _command.dispose();
    _http.close(force: true);
    super.dispose();
  }

  Future<void> _run() async {
    final command = _command.text.trim();
    if (command.isEmpty || _running) return;
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) {
      setState(() => _error = 'Admin session haipo. Ingia tena.');
      return;
    }
    final approved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Thibitisha command'),
        content: Text(
          'Command itaendeshwa kwenye Linux sandbox ya muda. '
          '${_allowNetwork ? 'Internet access itaruhusiwa kwa command hii.' : 'Internet access itazuiwa.'}\n\n'
          'Usiweke password, API key au taarifa za siri kwenye command.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ghairi')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Endesha')),
        ],
      ),
    );
    if (approved != true || !mounted) return;

    setState(() {
      _running = true;
      _error = null;
      _stdout = '';
      _stderr = '';
      _exitCode = null;
      _durationMs = null;
    });
    try {
      final request = await _http.postUrl(Uri.parse(widget.endpoint));
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${session.accessToken}');
      request.headers.contentType = ContentType.json;
      request.add(utf8.encode(jsonEncode({
        'agentAction': 'command_run',
        'command': command,
        'confirmed': true,
        'allowNetwork': _allowNetwork,
        'networkConfirmed': _allowNetwork,
      })));
      final response = await request.close().timeout(const Duration(seconds: 245));
      final raw = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 245));
      final decoded = jsonDecode(raw);
      if (decoded is! Map) throw Exception('Server response si sahihi.');
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(decoded['error']?.toString() ?? 'Command Runner error');
      }
      if (!mounted) return;
      setState(() {
        _exitCode = (decoded['exitCode'] as num?)?.toInt();
        _stdout = decoded['stdout']?.toString() ?? '';
        _stderr = decoded['stderr']?.toString() ?? '';
        _durationMs = (decoded['durationMs'] as num?)?.toInt();
        _running = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _running = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _example(String value) {
    setState(() {
      _command.text = value;
      _command.selection = TextSelection.collapsed(offset: value.length);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Row(children: [
                Icon(Icons.terminal, size: 25),
                SizedBox(width: 8),
                Expanded(child: Text('ETUZA Cloud Command Runner', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
              ]),
              const SizedBox(height: 6),
              const Text('Endesha Linux commands kwenye cloud sandbox. Hakuna Termux au installation inayohitajika kwenye simu.', style: TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 12),
              TextField(
                controller: _command,
                minLines: 2,
                maxLines: 5,
                autocorrect: false,
                enableSuggestions: false,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                decoration: const InputDecoration(
                  labelText: 'Linux command',
                  hintText: 'Mfano: python3 --version',
                  prefixIcon: Icon(Icons.code),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 4, children: [
                for (final item in ['pwd', 'ls -la', 'python3 --version', 'node --version', 'git --version'])
                  ActionChip(label: Text(item, style: const TextStyle(fontSize: 11)), onPressed: _running ? null : () => _example(item)),
              ]),
              const Divider(height: 20),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _allowNetwork,
                onChanged: _running ? null : (value) => setState(() => _allowNetwork = value),
                title: const Text('Ruhusu internet kwa command hii', style: TextStyle(fontSize: 13)),
                subtitle: const Text('Default OFF. Washa tu ikiwa unahitaji npm/pip downloads au web access.', style: TextStyle(fontSize: 11)),
              ),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _running ? null : _run,
                  icon: _running
                      ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.play_arrow),
                  label: Text(_running ? 'Inaendesha command...' : 'Endesha command'),
                ),
              ),
              const SizedBox(height: 8),
              const Text('Sandbox ni ya muda na husafishwa baada ya kila command. Kikomo cha command ni dakika 2. Usitumie sudo au kuweka secrets.', style: TextStyle(fontSize: 11, color: Colors.orangeAccent)),
              if (_error != null) Padding(
                padding: const EdgeInsets.only(top: 10),
                child: SelectableText(_error!, style: const TextStyle(color: Colors.orangeAccent)),
              ),
            ]),
          ),
        ),
        if (_exitCode != null) Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Expanded(child: Text('Matokeo ya command', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
                Text('Exit code: $_exitCode', style: TextStyle(color: _exitCode == 0 ? Colors.greenAccent : Colors.orangeAccent, fontWeight: FontWeight.bold)),
              ]),
              if (_durationMs != null) Text('Muda: ${(_durationMs! / 1000).toStringAsFixed(1)}s • Linux sandbox', style: const TextStyle(fontSize: 11, color: Colors.white60)),
              const Divider(),
              if (_stdout.isNotEmpty) ...[
                const Text('STDOUT', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.greenAccent)),
                const SizedBox(height: 4),
                SelectableText(_stdout, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              ],
              if (_stderr.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text('STDERR', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: Colors.orangeAccent)),
                const SizedBox(height: 4),
                SelectableText(_stderr, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              ],
              if (_stdout.isEmpty && _stderr.isEmpty) const Text('Command imekamilika bila output.'),
            ]),
          ),
        ),
      ],
    );
  }
}
