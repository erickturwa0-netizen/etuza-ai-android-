// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _smsChannel = MethodChannel('etuza.ai/sms');

class SmsAssistantPage extends StatefulWidget {
  const SmsAssistantPage({super.key});
  @override
  State<SmsAssistantPage> createState() => _SmsAssistantPageState();
}

class _SmsAssistantPageState extends State<SmsAssistantPage> {
  List<Map<String, dynamic>> _messages = [];
  bool _isDefault = false;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() { _loading = true; _error = null; });
    try {
      final isDefault = await _smsChannel.invokeMethod<bool>('isDefaultSmsApp') ?? false;
      final rows = await _smsChannel.invokeListMethod<dynamic>('getMessages') ?? [];
      if (!mounted) return;
      setState(() {
        _isDefault = isDefault;
        _messages = rows.map((row) => Map<String, dynamic>.from(row as Map)).toList();
      });
    } on PlatformException catch (error) {
      if (mounted) setState(() => _error = error.message ?? 'Imeshindikana kusoma SMS.');
    } catch (_) {
      if (mounted) setState(() => _error = 'Imeshindikana kufungua sehemu ya SMS.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _compose() async {
    final address = TextEditingController();
    final body = TextEditingController();
    final send = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tuma SMS'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: address, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Namba ya simu')),
            const SizedBox(height: 12),
            TextField(controller: body, minLines: 2, maxLines: 5, decoration: const InputDecoration(labelText: 'Ujumbe')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Ghairi')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Tuma')),
        ],
      ),
    );
    if (send != true) {
      address.dispose();
      body.dispose();
      return;
    }
    try {
      await _smsChannel.invokeMethod<bool>('sendSms', {'address': address.text.trim(), 'body': body.text.trim()});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('SMS imekabidhiwa kutumwa.')));
      await _refresh();
    } on PlatformException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message ?? 'SMS haikutumwa.')));
    } finally {
      address.dispose();
      body.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SMS Assistant'),
        actions: [
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh), tooltip: 'Refresh'),
          IconButton(onPressed: _compose, icon: const Icon(Icons.edit), tooltip: 'Tuma SMS'),
        ],
      ),
      body: Column(children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFF171F30), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFF343D56))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(_isDefault ? Icons.check_circle : Icons.info_outline, color: _isDefault ? Colors.greenAccent : Colors.orangeAccent),
              const SizedBox(width: 8),
              Expanded(child: Text(_isDefault ? 'ETUZA AI ndiyo programu ya SMS chaguomsingi.' : 'Programu ya SMS chaguomsingi bado ni nyingine.')),
            ]),
            const SizedBox(height: 8),
            const Text(
              'Majibu ya AI ya moja kwa moja bado yamezimwa. Usiweke ETUZA AI kuwa programu ya SMS chaguomsingi katika toleo hili la majaribio; utunzaji kamili wa SMS na MMS bado unaendelea.',
              style: TextStyle(color: Colors.white70, height: 1.35),
            ),
          ]),
        ),
        if (_error != null) Padding(padding: const EdgeInsets.all(12), child: Text(_error!, style: const TextStyle(color: Colors.orangeAccent))),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _messages.isEmpty
                  ? const Center(child: Text('Hakuna SMS zilizohifadhiwa na ETUZA AI bado.'))
                  : RefreshIndicator(
                      onRefresh: _refresh,
                      child: ListView.separated(
                        itemCount: _messages.length,
                        separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
                        itemBuilder: (context, index) {
                          final item = _messages[index];
                          final incoming = item['incoming'] == true;
                          final date = DateTime.fromMillisecondsSinceEpoch(item['timestamp'] as int);
                          final hour = date.hour.toString().padLeft(2, '0');
                          final minute = date.minute.toString().padLeft(2, '0');
                          return ListTile(
                            leading: CircleAvatar(child: Icon(incoming ? Icons.call_received : Icons.call_made)),
                            title: Text(item['address']?.toString() ?? 'Unknown'),
                            subtitle: Text(item['body']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis),
                            trailing: Text('$hour:$minute', style: const TextStyle(fontSize: 11, color: Colors.white60)),
                          );
                        },
                      ),
                    ),
        ),
      ]),
      floatingActionButton: FloatingActionButton(onPressed: _compose, child: const Icon(Icons.add)),
    );
  }
}
