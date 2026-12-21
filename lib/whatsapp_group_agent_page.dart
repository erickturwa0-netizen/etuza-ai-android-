// ignore_for_file: use_build_context_synchronously

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _whatsAppSocketUrl =
    'wss://etuza-tunnel-plus-web-etuzakis-projects.vercel.app/api/telegram-auth?mode=whatsapp';

class WhatsAppGroupAgentPage extends StatefulWidget {
  const WhatsAppGroupAgentPage({super.key});

  @override
  State<WhatsAppGroupAgentPage> createState() => _WhatsAppGroupAgentPageState();
}

class _WhatsAppGroupAgentPageState extends State<WhatsAppGroupAgentPage>
    with WidgetsBindingObserver {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _eventsScroll = ScrollController();

  WebSocket? _socket;
  StreamSubscription<dynamic>? _socketSubscription;
  Timer? _reconnectTimer;
  Timer? _heartbeatTimer;

  bool _checking = true;
  bool _isAdmin = false;
  bool _isConnecting = false;
  bool _wantsConnection = false;
  bool _emergencyStop = false;
  String _status = 'disconnected';
  String? _qr;
  String? _phoneMask;
  String? _error;
  String? _notice;
  final List<Map<String, dynamic>> _groups = [];
  final List<String> _events = [
    'WhatsApp Group Agent imefunguliwa. Unganisha Linked Device ili kuendelea.',
  ];

  SupabaseClient get _supabase => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAdmin();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    _socketSubscription?.cancel();
    try {
      _socket?.close(WebSocketStatus.normalClosure, 'ETUZA page closed');
    } catch (_) {}
    _email.dispose();
    _password.dispose();
    _eventsScroll.dispose();
    super.dispose();
  }

  bool get _hasAdminSession =>
      _supabase.auth.currentUser?.appMetadata['role'] == 'admin';

  Future<void> _checkAdmin() async {
    if (!mounted) return;
    setState(() {
      _isAdmin = _hasAdminSession;
      _checking = false;
    });
  }

  void _log(String value) {
    if (!mounted) return;
    setState(() {
      _events.insert(0, DateTime.now().toLocal().toString().substring(11, 19) + ' • ' + value);
      if (_events.length > 80) _events.removeRange(80, _events.length);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_eventsScroll.hasClients) {
        _eventsScroll.animateTo(
          0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _signInAdmin() async {
    if (_isConnecting) return;
    setState(() {
      _isConnecting = true;
      _error = null;
      _notice = null;
    });
    try {
      final result = await _supabase.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
      _password.clear();
      if (result.user?.appMetadata['role'] != 'admin') {
        await _supabase.auth.signOut();
        throw Exception('Akaunti hii si ETUZA Admin. Tumia akaunti yenye admin role.');
      }
      if (!mounted) return;
      setState(() {
        _isAdmin = true;
        _isConnecting = false;
        _notice = 'Admin session imeunganishwa.';
      });
      _log('ETUZA Admin ame-login.');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isConnecting = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _connect({bool reconnect = false}) async {
    if (_isConnecting || !_isAdmin || !mounted) return;
    final token = _supabase.auth.currentSession?.accessToken;
    if (token == null) {
      setState(() => _error = 'Admin session imeisha. Ingia tena.');
      return;
    }

    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _wantsConnection = true;
    setState(() {
      _isConnecting = true;
      _error = null;
      _notice = null;
      _qr = null;
      _status = reconnect ? 'reconnecting' : 'connecting';
    });

    try {
      final socket = await WebSocket.connect(
        _whatsAppSocketUrl,
        headers: {'Authorization': 'Bearer ' + token},
      ).timeout(const Duration(seconds: 25));
      if (!mounted || !_wantsConnection) {
        await socket.close(WebSocketStatus.normalClosure, 'Connection cancelled');
        return;
      }
      _socket = socket;
      _heartbeatTimer?.cancel();
      _heartbeatTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        if (_socket?.readyState == WebSocket.open) {
          _send({'type': 'ping'});
        }
      });
      _socketSubscription = socket.listen(
        _handleSocketMessage,
        onError: (Object error) {
          if (mounted) setState(() => _error = 'WebSocket: ' + error.toString());
        },
        onDone: _handleSocketClosed,
        cancelOnError: false,
      );
      setState(() {
        _isConnecting = false;
        if (_status == 'connecting') _status = 'initializing';
      });
      _log(reconnect
          ? 'WhatsApp session inaunganishwa tena.'
          : 'WhatsApp Linked Device connection imeanzishwa.');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isConnecting = false;
        _status = 'disconnected';
        _error = e.toString().replaceFirst('Exception: ', '');
      });
      _log('WebSocket connection imeshindwa.');
    }
  }

  void _handleSocketMessage(dynamic raw) {
    if (!mounted) return;
    try {
      final message = jsonDecode(raw.toString());
      if (message is! Map) return;
      final data = Map<String, dynamic>.from(message);
      final type = data['type']?.toString();

      if (type == 'qr') {
        setState(() {
          _qr = data['qr']?.toString();
          _status = 'pairing';
          _error = null;
          _notice = 'Fungua WhatsApp > Linked Devices > Link a Device na scan QR hii.';
        });
        _log('WhatsApp imetoa QR mpya ya pairing.');
        return;
      }

      if (type == 'heartbeat' || type == 'pong') return;

      if (type == 'status') {
        final next = data['status']?.toString() ?? 'disconnected';
        setState(() {
          _status = next;
          _phoneMask = data['phoneMask']?.toString() ?? _phoneMask;
          _emergencyStop = data['emergencyStop'] == true;
          if (next == 'connected') {
            _qr = null;
            _error = null;
            _notice = 'WhatsApp Linked Device imeunganishwa.';
          } else if (next == 'logged_out') {
            _qr = null;
            _notice = 'Device imeondolewa. Scan QR mpya ili kuunganisha tena.';
          }
        });
        _log(data['message']?.toString() ?? 'WhatsApp status: ' + next);
        final reconnectSeconds = data['reconnectAfterSeconds'];
        if (_wantsConnection && reconnectSeconds is num && reconnectSeconds > 0) {
          _schedulePlannedReconnect(reconnectSeconds.toInt());
        }
        if (next == 'connected') _send({'type': 'groups.list'});
        return;
      }

      if (type == 'groups.list.result') {
        final groups = (data['groups'] as List? ?? [])
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
        setState(() {
          _groups
            ..clear()
            ..addAll(groups);
          _notice = groups.length.toString() + ' makundi yamepatikana kwenye akaunti yako.';
        });
        _log(groups.length.toString() + ' makundi yamepakiwa.');
        return;
      }

      if (type == 'group.allowlist.result') {
        final jid = data['groupJid']?.toString();
        final allowed = data['allowed'] == true;
        setState(() {
          final index = _groups.indexWhere((group) => group['jid'] == jid);
          if (index >= 0) _groups[index] = {..._groups[index], 'allowlisted': allowed};
        });
        _log(allowed ? 'Kundi limeongezwa kwenye allowlist.' : 'Kundi limeondolewa kwenye allowlist.');
        return;
      }

      if (type == 'group.action.result') {
        if (data['ok'] == true) {
          _log('Group action imekamilika kwa mafanikio.');
          setState(() => _notice = 'Kitendo cha kundi kimekamilika.');
        } else {
          final reason = data['error']?.toString() ?? 'Group action imeshindwa.';
          _log(reason);
          setState(() => _error = reason);
        }
        return;
      }

      if (type == 'group.event') {
        final event = data['event']?.toString() ?? 'group';
        final action = data['action']?.toString() ?? 'updated';
        _log('WhatsApp group event: ' + event + ' • ' + action);
        return;
      }

      if (type == 'emergency_stop.result') {
        setState(() {
          _emergencyStop = data['enabled'] == true;
          _notice = _emergencyStop ? 'Emergency Stop imewashwa.' : 'Emergency Stop imezimwa.';
        });
        _log(_emergencyStop ? 'Emergency Stop ON.' : 'Emergency Stop OFF.');
        return;
      }

      if (type == 'error') {
        final code = data['code']?.toString() ?? '';
        final text = data['message']?.toString() ?? 'Ombi limeshindwa.';
        if ({
          'SESSION_ALREADY_ACTIVE',
          'WHATSAPP_ENCRYPTION_NOT_CONFIGURED',
          'WHATSAPP_DATABASE_NOT_CONFIGURED',
        }.contains(code)) {
          _wantsConnection = false;
          _reconnectTimer?.cancel();
          _heartbeatTimer?.cancel();
        }
        setState(() {
          _error = text;
          if (code == 'SESSION_ALREADY_ACTIVE') {
            _status = 'disconnected';
            _isConnecting = false;
          }
        });
        _log('Server: ' + text);
      }
    } catch (e) {
      _log('Jibu la WhatsApp server halikusomeka.');
    }
  }

  void _schedulePlannedReconnect(int seconds) {
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: seconds), () {
      if (!_wantsConnection || !mounted || _socket == null) return;
      setState(() => _status = 'reconnecting');
      _send({'type': 'reconnect'});
    });
  }

  void _handleSocketClosed() {
    _socketSubscription = null;
    _socket = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    if (!mounted) return;
    if (_wantsConnection) {
      setState(() {
        _status = 'reconnecting';
        _qr = null;
        _isConnecting = false;
        _notice = 'Server imefunga connection ya muda. Inaunganisha tena kwa session iliyohifadhiwa.';
      });
      _log('WebSocket imefungwa; reconnect itafanyika.');
      _reconnectTimer = Timer(const Duration(seconds: 3), () {
        if (_wantsConnection && mounted) _connect(reconnect: true);
      });
    } else {
      setState(() {
        if (_status != 'logged_out') _status = 'disconnected';
        _isConnecting = false;
      });
    }
  }

  void _send(Map<String, dynamic> body) {
    final socket = _socket;
    if (socket == null || socket.readyState != WebSocket.open) {
      setState(() => _error = 'WhatsApp connection haipo. Unganisha tena.');
      return;
    }
    try {
      socket.add(jsonEncode({
        ...body,
        'requestId': DateTime.now().microsecondsSinceEpoch.toString(),
      }));
    } catch (e) {
      setState(() => _error = 'Imeshindikana kutuma ombi: ' + e.toString());
    }
  }

  Future<void> _disconnect() async {
    _wantsConnection = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _send({'type': 'disconnect'});
    await Future.delayed(const Duration(milliseconds: 250));
    try {
      await _socket?.close(WebSocketStatus.normalClosure, 'User stopped session');
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _status = 'disconnected';
      _qr = null;
      _isConnecting = false;
      _notice = 'Connection imesitishwa; session imehifadhiwa kwa reconnect.';
    });
    _log('WhatsApp session imesitishwa bila ku-unlink account.');
  }

  Future<void> _unlink() async {
    final approved = await _confirm(
      'Unlink WhatsApp Linked Device?',
      'Hii itaondoa pairing ya ETUZA kutoka WhatsApp. Ili kuunganisha tena utahitaji kuscan QR mpya. Una uhakika?',
    );
    if (!approved) return;
    _wantsConnection = false;
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _send({'type': 'unlink', 'confirmed': true});
    await Future.delayed(const Duration(milliseconds: 400));
    try {
      await _socket?.close(WebSocketStatus.normalClosure, 'Owner unlinked device');
    } catch (_) {}
    if (mounted) {
      setState(() {
        _status = 'logged_out';
        _qr = null;
        _phoneMask = null;
      });
    }
  }

  void _toggleEmergencyStop() {
    final next = !_emergencyStop;
    _send({'type': 'emergency_stop', 'enabled': next});
  }

  void _refreshGroups() => _send({'type': 'groups.list'});

  Future<bool> _confirm(String title, String detail) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: Text(detail),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Ghairi'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Thibitisha'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _runGroupAction(
    String groupJid,
    String action, {
    String? value,
    bool? enabled,
    String? phoneNumber,
  }) async {
    if (_emergencyStop) {
      setState(() => _error = 'Emergency Stop imewashwa. Zima kwanza kabla ya group actions.');
      return;
    }
    final detail = switch (action) {
      'add_participant' => 'ETUZA itajaribu direct-add kwa namba ' + (phoneNumber ?? '') + '. Kama WhatsApp privacy hairuhusu, mtu huyo atarukwa; hakuna invitation link itakayotumwa.',
      'remove_participant' => 'ETUZA itamwondoa mwanachama huyu kutoka kwenye kundi.',
      'set_subject' => 'Jina la kundi litabadilishwa kuwa: ' + (value ?? ''),
      'set_description' => 'Maelezo ya kundi yatabadilishwa.',
      'set_announcement_only' => enabled == true
          ? 'Admins pekee ndio watakaoweza kutuma ujumbe kwenye kundi.'
          : 'Wanachama wote wataruhusiwa kutuma ujumbe.',
      'set_info_admins_only' => enabled == true
          ? 'Admins pekee ndio watakaoweza kubadilisha taarifa/settings za kundi.'
          : 'Wanachama wote wataruhusiwa kubadilisha taarifa/settings.',
      _ => 'Endesha group action hii?',
    };
    if (!await _confirm('Idhinisha group action?', detail)) return;
    _send({
      'type': 'group.action',
      'groupJid': groupJid,
      'action': action,
      'confirmed': true,
      if (value != null) 'value': value,
      if (enabled != null) 'enabled': enabled,
      if (phoneNumber != null) 'phoneNumber': phoneNumber,
    });
  }

  Future<void> _manageGroup(Map<String, dynamic> group) async {
    final jid = group['jid']?.toString() ?? '';
    if (jid.isEmpty) return;
    final subject = TextEditingController(text: group['subject']?.toString() ?? '');
    final description = TextEditingController(text: group['description']?.toString() ?? '');
    final memberPhone = TextEditingController();
    bool announce = group['announce'] == true;
    bool infoLocked = group['restrict'] == true;
    bool allowlisted = group['allowlisted'] == true;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialog) => AlertDialog(
          title: Text(group['subject']?.toString() ?? 'Manage WhatsApp group'),
          content: SizedBox(
            width: 520,
            height: MediaQuery.of(dialogContext).size.height * .68,
            child: ListView(
              children: [
                Text(
                  jid,
                  style: const TextStyle(fontSize: 10, color: Colors.white54),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Allowlist this group'),
                  subtitle: const Text('Group agent itaruhusiwa kufanya vitendo hapa tu.'),
                  value: allowlisted,
                  onChanged: (value) {
                    setDialog(() => allowlisted = value);
                    _send({'type': 'group.allowlist', 'groupJid': jid, 'allowed': value});
                  },
                ),
                const Divider(),
                const Text('Group information', style: TextStyle(fontWeight: FontWeight.bold)),
                TextField(
                  controller: subject,
                  maxLength: 25,
                  decoration: const InputDecoration(labelText: 'Jina la kundi'),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => _runGroupAction(jid, 'set_subject', value: subject.text.trim()),
                    child: const Text('Badili jina'),
                  ),
                ),
                TextField(
                  controller: description,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 500,
                  decoration: const InputDecoration(labelText: 'Maelezo ya kundi'),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => _runGroupAction(jid, 'set_description', value: description.text.trim()),
                    child: const Text('Badili maelezo'),
                  ),
                ),
                const Divider(),
                const Text('Group permissions', style: TextStyle(fontWeight: FontWeight.bold)),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Admins pekee watume ujumbe'),
                  value: announce,
                  onChanged: (value) {
                    setDialog(() => announce = value);
                    _runGroupAction(jid, 'set_announcement_only', enabled: value);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Admins pekee wahariri taarifa'),
                  value: infoLocked,
                  onChanged: (value) {
                    setDialog(() => infoLocked = value);
                    _runGroupAction(jid, 'set_info_admins_only', enabled: value);
                  },
                ),
                const Divider(),
                const Text('Manage participants', style: TextStyle(fontWeight: FontWeight.bold)),
                TextField(
                  controller: memberPhone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Namba yenye country code',
                    hintText: '+2557XXXXXXXX',
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _runGroupAction(
                          jid,
                          'add_participant',
                          phoneNumber: memberPhone.text.trim(),
                        ),
                        icon: const Icon(Icons.person_add_alt_1, size: 16),
                        label: const Text('Direct-add'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _runGroupAction(
                          jid,
                          'remove_participant',
                          phoneNumber: memberPhone.text.trim(),
                        ),
                        icon: const Icon(Icons.person_remove_outlined, size: 16),
                        label: const Text('Remove'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'Vitendo vyote vinahitaji admin wa kundi na idhini ya mmiliki. WhatsApp privacy ikikataa direct-add, hakuna invite link itakayotumwa.',
                  style: TextStyle(fontSize: 11, color: Colors.white60, height: 1.4),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Funga'),
            ),
          ],
        ),
      ),
    );
    subject.dispose();
    description.dispose();
    memberPhone.dispose();
  }

  Widget _loginPanel() => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.admin_panel_settings_outlined, size: 54, color: Color(0xFF9A91FF)),
                const SizedBox(height: 14),
                const Text('ETUZA Admin login inahitajika', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                const Text(
                  'WhatsApp Linked Device itatumia akaunti yako ya kawaida. Ingia kwa ETUZA admin ili kuanza pairing.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Admin email'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _password,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Admin password'),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _isConnecting ? null : _signInAdmin,
                    child: Text(_isConnecting ? 'Inaingia...' : 'Ingia kama admin'),
                  ),
                ),
                if (_error != null) Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(_error!, style: const TextStyle(color: Colors.orangeAccent)),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _connectionPanel() {
    final connected = _status == 'connected';
    final active = connected || _status == 'pairing' || _status == 'connecting' || _status == 'reconnecting' || _status == 'initializing';
    return Card(
      color: const Color(0xFF151B2B),
      margin: const EdgeInsets.all(14),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: connected ? const Color(0xFF173B2C) : const Color(0xFF332719),
                  child: Icon(
                    connected ? Icons.verified_user_outlined : Icons.qr_code_2,
                    color: connected ? Colors.greenAccent : Colors.orangeAccent,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('WhatsApp Linked Device', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      Text(
                        connected
                            ? 'Imeunganishwa • ' + (_phoneMask ?? 'WhatsApp account')
                            : _status.toUpperCase(),
                        style: TextStyle(
                          color: connected ? Colors.greenAccent : Colors.orangeAccent,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh group list',
                  onPressed: connected ? _refreshGroups : null,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Hii ni personal WhatsApp yako kupitia Linked Devices. Baileys ni library isiyo rasmi ya WhatsApp Web; WhatsApp inaweza kubadilisha protocol na kuweka vikwazo kwa akaunti.',
              style: TextStyle(fontSize: 11, color: Colors.white60, height: 1.4),
            ),
            if (_qr != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    const Text(
                      'Scan ndani ya WhatsApp',
                      style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    QrImageView(
                      data: _qr!,
                      size: 220,
                      backgroundColor: Colors.white,
                      errorCorrectionLevel: QrErrorCorrectLevel.M,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'WhatsApp > Linked Devices > Link a Device',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.black87, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Usishare QR hii au screenshot yake. QR inamaliza muda; app inaweza kukuonyesha QR mpya.',
                style: TextStyle(color: Colors.orangeAccent, fontSize: 11),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!active)
                  FilledButton.icon(
                    onPressed: _isConnecting ? null : () => _connect(),
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('Link WhatsApp kwa QR'),
                  ),
                if (active)
                  OutlinedButton.icon(
                    onPressed: _disconnect,
                    icon: const Icon(Icons.pause_circle_outline),
                    label: const Text('Stop connection'),
                  ),
                if (connected)
                  OutlinedButton.icon(
                    onPressed: _unlink,
                    icon: const Icon(Icons.link_off),
                    label: const Text('Unlink device'),
                  ),
                if (_isConnecting)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
                  ),
              ],
            ),
            if (_notice != null) Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_notice!, style: const TextStyle(color: Colors.lightBlueAccent, fontSize: 12)),
            ),
            if (_error != null) Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_error!, style: const TextStyle(color: Colors.orangeAccent, fontSize: 12)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _groupsTab() => ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          _connectionPanel(),
          if (_status == 'connected') ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Makundi ambayo akaunti yako imejiunga nayo', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  Text(_groups.length.toString(), style: const TextStyle(color: Colors.white60)),
                ],
              ),
            ),
            if (_groups.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('Bonyeza refresh ili kupakia makundi ya WhatsApp account hii.'),
              ),
            ..._groups.map((group) {
              final allowed = group['allowlisted'] == true;
              return Card(
                margin: const EdgeInsets.fromLTRB(14, 4, 14, 6),
                color: const Color(0xFF151B2B),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: allowed ? const Color(0xFF173B2C) : const Color(0xFF263044),
                    child: Icon(Icons.groups_outlined, color: allowed ? Colors.greenAccent : Colors.white70),
                  ),
                  title: Text(group['subject']?.toString() ?? 'WhatsApp Group', maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    (group['participantsCount'] ?? 0).toString() + ' members • ' + (allowed ? 'Allowlisted' : 'Read only'),
                    style: const TextStyle(fontSize: 11, color: Colors.white60),
                  ),
                  trailing: IconButton(
                    tooltip: 'Manage group',
                    onPressed: () => _manageGroup(group),
                    icon: const Icon(Icons.settings_outlined),
                  ),
                  onTap: () => _manageGroup(group),
                ),
              );
            }),
          ],
        ],
      );

  Widget _activityTab() => ListView(
        controller: _eventsScroll,
        padding: const EdgeInsets.all(12),
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Emergency Stop'),
            subtitle: const Text('Ikishawashwa, group actions zote zinakataliwa na server.'),
            secondary: Icon(
              Icons.emergency,
              color: _emergencyStop ? Colors.redAccent : Colors.greenAccent,
            ),
            value: _emergencyStop,
            onChanged: _status == 'connected'
                ? (_) => _toggleEmergencyStop()
                : null,
          ),
          const Divider(),
          const Text('Live activity', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ..._events.map((event) => ListTile(
                dense: true,
                leading: const Icon(Icons.history, size: 17, color: Colors.white54),
                title: Text(event, style: const TextStyle(fontSize: 12)),
              )),
        ],
      );

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _wantsConnection && _socket == null && !_isConnecting) {
      _connect(reconnect: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (!_isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('WhatsApp Group Agent')),
        body: _loginPanel(),
      );
    }
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('WhatsApp Group Agent', style: TextStyle(fontWeight: FontWeight.bold)),
          actions: [
            IconButton(
              tooltip: _emergencyStop ? 'Emergency Stop ON' : 'Emergency Stop OFF',
              onPressed: _status == 'connected' ? _toggleEmergencyStop : null,
              icon: Icon(
                Icons.power_settings_new,
                color: _emergencyStop ? Colors.redAccent : Colors.greenAccent,
              ),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.groups_outlined), text: 'Makundi'),
              Tab(icon: Icon(Icons.receipt_long_outlined), text: 'Activity'),
            ],
          ),
        ),
        body: Column(
          children: [
            if (_isConnecting) const LinearProgressIndicator(minHeight: 2),
            Expanded(child: TabBarView(children: [_groupsTab(), _activityTab()])),
          ],
        ),
      ),
    );
  }
}
