import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _PortResult {
  const _PortResult(this.port, this.open);
  final int port;
  final bool open;
}

class NetworkLabPage extends StatefulWidget {
  const NetworkLabPage({super.key});

  @override
  State<NetworkLabPage> createState() => _NetworkLabPageState();
}

class _NetworkLabPageState extends State<NetworkLabPage> {
  final _http = HttpClient();
  final _host = TextEditingController();
  final _resolver = TextEditingController(text: '8.8.8.8');
  final _sshPort = TextEditingController(text: '22');
  final _tlsPort = TextEditingController(text: '443');
  final _scanPorts = TextEditingController(text: '22,53,80,443,853,8080,8443,10086');
  final _scope = TextEditingController();

  List<ConnectivityResult> _connectivity = [];
  List<String> _localAddresses = [];
  Map<String, dynamic>? _isp;
  List<_PortResult> _scanResults = [];
  List<Map<String, dynamic>> _serverProfiles = [];
  List<Map<String, dynamic>> _profileTestResults = [];
  String? _selectedProfileId;
  bool _loadingNetwork = false;
  bool _loadingProfiles = false;
  bool _testingProfiles = false;
  bool _lookingUpIsp = false;
  bool _testingTunnel = false;
  bool _scanning = false;
  bool _sharePublicIp = false;
  bool _authorizedScope = false;
  bool? _dnsReachable;
  bool? _sshReachable;
  bool? _tlsReachable;
  String? _networkError;
  String? _testMessage;
  String? _scanError;

  @override
  void initState() {
    super.initState();
    _refreshLocalNetwork();
  }

  @override
  void dispose() {
    _http.close(force: true);
    _host.dispose();
    _resolver.dispose();
    _sshPort.dispose();
    _tlsPort.dispose();
    _scanPorts.dispose();
    _scope.dispose();
    super.dispose();
  }

  String _connectionName(ConnectivityResult value) {
    switch (value) {
      case ConnectivityResult.wifi:
        return 'Wi-Fi';
      case ConnectivityResult.mobile:
        return 'Mobile / Cellular';
      case ConnectivityResult.ethernet:
        return 'Ethernet';
      case ConnectivityResult.vpn:
        return 'VPN';
      case ConnectivityResult.bluetooth:
        return 'Bluetooth';
      case ConnectivityResult.satellite:
        return 'Satellite';
      case ConnectivityResult.none:
        return 'Offline';
      case ConnectivityResult.other:
        return 'Other';
    }
  }

  Future<void> _refreshLocalNetwork() async {
    setState(() {
      _loadingNetwork = true;
      _networkError = null;
    });
    try {
      final values = await Future.wait([
        Connectivity().checkConnectivity(),
        NetworkInterface.list(
          includeLoopback: false,
          includeLinkLocal: false,
          type: InternetAddressType.IPv4,
        ),
      ]);
      final interfaces = values[1] as List<NetworkInterface>;
      final addresses = interfaces
          .expand((item) => item.addresses)
          .map((item) => item.address)
          .toSet()
          .toList();
      if (!mounted) return;
      setState(() {
        _connectivity = (values[0] as List<ConnectivityResult>).toList();
        _localAddresses = addresses;
        _loadingNetwork = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingNetwork = false;
        _networkError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _lookupIsp() async {
    if (!_sharePublicIp || _lookingUpIsp) return;
    setState(() {
      _lookingUpIsp = true;
      _networkError = null;
      _isp = null;
    });
    try {
      final request = await _http.getUrl(Uri.parse('https://ipwho.is/'));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      final raw = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(raw);
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          decoded is! Map ||
          decoded['success'] != true) {
        throw Exception(decoded is Map
            ? (decoded['message']?.toString() ?? 'ISP lookup haikupatikana.')
            : 'ISP lookup response si sahihi.');
      }
      final connection = decoded['connection'] is Map
          ? Map<String, dynamic>.from(decoded['connection'])
          : <String, dynamic>{};
      final location = <String>[
        decoded['city']?.toString() ?? '',
        decoded['region']?.toString() ?? '',
        decoded['country']?.toString() ?? '',
      ].where((value) => value.isNotEmpty).join(', ');
      if (!mounted) return;
      setState(() {
        _isp = {
          'ip': decoded['ip']?.toString() ?? '',
          'location': location,
          'isp': connection['isp']?.toString() ??
              connection['org']?.toString() ??
              'Haijatambuliwa',
          'asn': connection['asn']?.toString() ?? '',
          'org': connection['org']?.toString() ?? '',
          'domain': connection['domain']?.toString() ?? '',
          'type': connection['connection_type']?.toString() ?? '',
        };
        _lookingUpIsp = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _lookingUpIsp = false;
        _networkError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _loadServerProfiles() async {
    if (_loadingProfiles) return;
    final token = Supabase.instance.client.auth.currentSession?.accessToken;
    if (token == null) {
      setState(() => _networkError = 'Admin session haipo. Ingia tena.');
      return;
    }
    setState(() {
      _loadingProfiles = true;
      _networkError = null;
    });
    try {
      final request = await _http.postUrl(Uri.parse(
        'https://etuza-tunnel-plus-web-etuzakis-projects.vercel.app/api/ai-chat',
      ));
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer $token',
      );
      request.headers.contentType = ContentType.json;
      request.add(utf8.encode(jsonEncode({
        'agentAction': 'network_profiles_list',
      })));
      final response = await request.close().timeout(
        const Duration(seconds: 25),
      );
      final raw = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(raw);
      if (decoded is! Map ||
          response.statusCode < 200 ||
          response.statusCode >= 300 ||
          decoded['success'] != true) {
        throw Exception(decoded is Map
            ? (decoded['error']?.toString() ?? 'Server profiles hazikupatikana.')
            : 'Server response si sahihi.');
      }
      final profiles = (decoded['profiles'] as List? ?? [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .where((item) =>
              (item['host']?.toString().trim().isNotEmpty ?? false) &&
              (item['dnsResolver']?.toString().trim().isNotEmpty ?? false))
          .toList();
      if (!mounted) return;
      setState(() {
        _serverProfiles = profiles;
        _profileTestResults = [];
        _selectedProfileId = profiles.isEmpty
            ? null
            : profiles.first['id']?.toString();
        _loadingProfiles = false;
      });
      if (profiles.isEmpty) {
        setState(() => _networkError = 'Hakuna server profiles zilizo enabled zenye host na DNS resolver.');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingProfiles = false;
        _networkError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  String _resolverForProfile(Map<String, dynamic> profile) =>
      (profile['dnsResolver']?.toString() ?? '').trim().split(':').first;

  bool _profileEngineSupported(String type) {
    final normalized = type.toLowerCase();
    return normalized.contains('dnstt') || normalized.contains('slipstream');
  }

  void _applySelectedProfile(String? id) {
    if (id == null) return;
    final matches = _serverProfiles.where(
      (profile) => profile['id']?.toString() == id,
    );
    if (matches.isEmpty) return;
    final profile = matches.first;
    setState(() => _selectedProfileId = id);
    _host.text = profile['host']?.toString() ?? '';
    _resolver.text = _resolverForProfile(profile);
    _sshPort.text = (profile['sshPort'] ?? 22).toString();
  }

  Future<Map<String, dynamic>> _timeProbe(
    Future<bool> Function() action,
  ) async {
    final stopwatch = Stopwatch()..start();
    final reachable = await action();
    stopwatch.stop();
    return {
      'reachable': reachable,
      'latencyMs': stopwatch.elapsedMilliseconds,
    };
  }

  Future<Map<String, dynamic>> _testServerProfile(
    Map<String, dynamic> profile,
  ) async {
    final host = (profile['host']?.toString() ?? '').trim();
    final resolver = _resolverForProfile(profile);
    final rawPort = profile['sshPort'];
    final sshPort = rawPort is num
        ? rawPort.toInt()
        : int.tryParse(rawPort?.toString() ?? '') ?? 22;
    final type = profile['tunnelType']?.toString() ?? 'unknown';
    final supported = _profileEngineSupported(type);
    if (!_validHost(host) ||
        InternetAddress.tryParse(resolver)?.type != InternetAddressType.IPv4 ||
        sshPort < 1 ||
        sshPort > 65535) {
      return {
        ...profile,
        'dnsReachable': false,
        'sshReachable': false,
        'engineSupported': supported,
        'diagnosticError': 'Profile host, resolver au SSH port si sahihi.',
      };
    }
    final values = await Future.wait([
      _timeProbe(() => _probeDnsUdp(resolver)),
      _timeProbe(() => _probeTcp(host, sshPort)),
    ]);
    return {
      ...profile,
      'dnsReachable': values[0]['reachable'] == true,
      'dnsLatencyMs': values[0]['latencyMs'],
      'sshReachable': values[1]['reachable'] == true,
      'sshLatencyMs': values[1]['latencyMs'],
      'engineSupported': supported,
      'diagnosticError': '',
    };
  }

  Future<void> _runProfileAdvisor() async {
    if (_testingProfiles) return;
    if (_serverProfiles.isEmpty) {
      await _loadServerProfiles();
      if (_serverProfiles.isEmpty || !mounted) return;
    }
    setState(() {
      _testingProfiles = true;
      _profileTestResults = [];
    });
    try {
      final results = <Map<String, dynamic>>[];
      final profiles = _serverProfiles.take(20).toList();
      for (var index = 0; index < profiles.length; index += 4) {
        final batch = profiles.skip(index).take(4);
        results.addAll(await Future.wait(
          batch.map(_testServerProfile),
        ));
      }
      int score(Map<String, dynamic> result) {
        final dns = result['dnsReachable'] == true;
        final ssh = result['sshReachable'] == true;
        final supported = result['engineSupported'] == true;
        if (supported && dns && ssh) return 0;
        if (supported && (dns || ssh)) return 1;
        if (dns && ssh) return 2;
        if (dns || ssh) return 3;
        return 4;
      }
      results.sort((a, b) {
        final rank = score(a).compareTo(score(b));
        if (rank != 0) return rank;
        final aLatency = (a['dnsLatencyMs'] is num ? (a['dnsLatencyMs'] as num).toInt() : 999999) +
            (a['sshLatencyMs'] is num ? (a['sshLatencyMs'] as num).toInt() : 999999);
        final bLatency = (b['dnsLatencyMs'] is num ? (b['dnsLatencyMs'] as num).toInt() : 999999) +
            (b['sshLatencyMs'] is num ? (b['sshLatencyMs'] as num).toInt() : 999999);
        return aLatency.compareTo(bLatency);
      });
      if (!mounted) return;
      setState(() {
        _profileTestResults = results;
        _testingProfiles = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _testingProfiles = false;
        _networkError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  InternetAddress _resolverAddress([String? configured]) {
    final raw = (configured ?? _resolver.text).trim().split(':').first;
    final address = InternetAddress.tryParse(raw);
    if (address == null || address.type != InternetAddressType.IPv4) {
      throw Exception('DNS resolver iwe IPv4 address, mfano 8.8.8.8.');
    }
    return address;
  }

  Future<bool> _probeDnsUdp([String? configuredResolver]) async {
    final server = _resolverAddress(configuredResolver);
    final id = Random.secure().nextInt(65536);
    final labels = 'example.com'.split('.');
    final query = <int>[
      (id >> 8) & 0xff, id & 0xff,
      0x01, 0x00,
      0x00, 0x01,
      0x00, 0x00,
      0x00, 0x00,
      0x00, 0x00,
      for (final label in labels) ...[
        label.length,
        ...utf8.encode(label),
      ],
      0x00, 0x00, 0x01, 0x00, 0x01,
    ];
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    StreamSubscription<RawSocketEvent>? subscription;
    try {
      final completer = Completer<bool>();
      subscription = socket.listen((event) {
        if (event != RawSocketEvent.read || completer.isCompleted) return;
        final packet = socket.receive();
        if (packet == null || packet.data.length < 12) return;
        final data = packet.data;
        final matchesId = data[0] == ((id >> 8) & 0xff) && data[1] == (id & 0xff);
        final isResponse = (data[2] & 0x80) != 0;
        if (matchesId && isResponse) completer.complete(true);
      });
      socket.send(query, server, 53);
      return await completer.future.timeout(
        const Duration(seconds: 3),
        onTimeout: () => false,
      );
    } finally {
      await subscription?.cancel();
      socket.close();
    }
  }

  Future<InternetAddress> _resolveHost(String host) async {
    final literal = InternetAddress.tryParse(host);
    if (literal != null) return literal;
    final results = await InternetAddress.lookup(host).timeout(
      const Duration(seconds: 5),
    );
    if (results.isEmpty) throw Exception('Host haijatatuliwa kwenye DNS.');
    return results.first;
  }

  Future<bool> _probeTcp(String host, int port) async {
    final address = await _resolveHost(host);
    try {
      final socket = await Socket.connect(
        address,
        port,
        timeout: const Duration(seconds: 3),
      );
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _probeTls(String host, int port) async {
    try {
      final socket = await SecureSocket.connect(
        host,
        port,
        timeout: const Duration(seconds: 4),
      );
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _testTunnelPath() async {
    final host = _host.text.trim();
    final resolver = _resolver.text.trim();
    final sshPort = int.tryParse(_sshPort.text.trim());
    final tlsPort = int.tryParse(_tlsPort.text.trim());
    if (!_validHost(host) ||
        resolver.isEmpty ||
        sshPort == null ||
        sshPort < 1 ||
        sshPort > 65535 ||
        tlsPort == null ||
        tlsPort < 1 ||
        tlsPort > 65535) {
      setState(() => _networkError =
          'Weka host, IPv4 DNS resolver na port namba sahihi.');
      return;
    }
    setState(() {
      _testingTunnel = true;
      _testMessage = null;
      _networkError = null;
      _dnsReachable = null;
      _sshReachable = null;
      _tlsReachable = null;
    });
    try {
      final results = await Future.wait([
        _probeDnsUdp(),
        _probeTcp(host, sshPort),
        _probeTls(host, tlsPort),
      ]);
      if (!mounted) return;
      final dnsOk = results[0];
      final sshOk = results[1];
      final tlsOk = results[2];
      final notes = <String>[];
      if (dnsOk && sshOk) {
        notes.add(
          'DNS UDP na SSH TCP vinafikiwa. DNSTT + SSH na Slipstream + SSH ni wagombea wa kujaribiwa kwenye ETUZA Tunnel.',
        );
      } else if (dnsOk) {
        notes.add(
          'DNS UDP inajibu, lakini SSH port haijafikiwa. Kagua SSH host/port au tumia profile yenye transport inayolingana.',
        );
      } else if (tlsOk) {
        notes.add(
          'TLS port inafikiwa lakini DNS UDP haijajibu. Profile ya WebSocket/TLS inaweza kuwa chaguo la kuchunguza kama server na client engine vinaiunga mkono.',
        );
      } else {
        notes.add(
          'Vipimo hivi havijapata njia inayothibitishwa. Kagua host, resolver, firewall, data balance na APN.',
        );
      }
      notes.add(
        'Hiki ni kipimo cha DNS/TCP/TLS reachability tu; hakithibitishi handshake ya DNSTT, Slipstream, SSH au VLESS.',
      );
      if (!mounted) return;
      setState(() {
        _dnsReachable = dnsOk;
        _sshReachable = sshOk;
        _tlsReachable = tlsOk;
        _testMessage = notes.join('\n\n');
        _testingTunnel = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _testingTunnel = false;
        _networkError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  bool _validHost(String value) {
    if (value.isEmpty || value.length > 253 || value.contains('/') ||
        value.contains('://') || value.contains(RegExp(r'\s'))) {
      return false;
    }
    if (InternetAddress.tryParse(value) != null) return true;
    return RegExp(r'^(?=.{1,253}$)[A-Za-z0-9](?:[A-Za-z0-9.-]*[A-Za-z0-9])?$')
        .hasMatch(value);
  }

  List<int> _parsePorts(String value) {
    final ports = <int>{};
    for (final raw in value.split(',')) {
      final token = raw.trim();
      if (token.isEmpty) continue;
      if (token.contains('-')) {
        final parts = token.split('-');
        if (parts.length != 2) throw Exception('Port range si sahihi: $token');
        final start = int.tryParse(parts[0].trim());
        final end = int.tryParse(parts[1].trim());
        if (start == null || end == null || start < 1 || end > 65535 ||
            end < start || end - start + 1 > 64) {
          throw Exception('Port range hairuhusiwi: $token');
        }
        for (var port = start; port <= end; port++) {
          ports.add(port);
        }
      } else {
        final port = int.tryParse(token);
        if (port == null || port < 1 || port > 65535) {
          throw Exception('Port si sahihi: $token');
        }
        ports.add(port);
      }
      if (ports.length > 64) throw Exception('Scan imewekewa kikomo cha ports 64 kwa host moja.');
    }
    if (ports.isEmpty) throw Exception('Weka angalau port moja.');
    return ports.toList()..sort();
  }

  Future<_PortResult> _scanPort(InternetAddress address, int port) async {
    try {
      final socket = await Socket.connect(
        address,
        port,
        timeout: const Duration(milliseconds: 1100),
      );
      socket.destroy();
      return _PortResult(port, true);
    } catch (_) {
      return _PortResult(port, false);
    }
  }

  Future<void> _runPortScan() async {
    if (_scanning) return;
    final host = _host.text.trim();
    if (!_validHost(host)) {
      setState(() => _scanError = 'Weka hostname au IP moja tu; CIDR na subnet scans haziruhusiwi.');
      return;
    }
    if (!_authorizedScope || _scope.text.trim().length < 5) {
      setState(() => _scanError = 'Thibitisha kuwa una ruhusa na eleza asset unayomiliki au uliyopewa ruhusa.');
      return;
    }

    late List<int> ports;
    try {
      ports = _parsePorts(_scanPorts.text);
    } catch (e) {
      setState(() => _scanError = e.toString().replaceFirst('Exception: ', ''));
      return;
    }

    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Thibitisha authorized port scan'),
        content: Text(
          'Target: $host\nScope: ${_scope.text.trim()}\nPorts: ${ports.length}\n\nHii ni TCP connect scan ya host moja tu. Hakuna stealth, exploitation au subnet sweep.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Ghairi'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Anza scan'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;

    setState(() {
      _scanning = true;
      _scanError = null;
      _scanResults = [];
    });
    try {
      final address = await _resolveHost(host);
      final results = <_PortResult>[];
      for (var i = 0; i < ports.length; i += 8) {
        final batch = ports.skip(i).take(8);
        results.addAll(await Future.wait(
          batch.map((port) => _scanPort(address, port)),
        ));
      }
      if (!mounted) return;
      setState(() {
        _scanResults = results;
        _scanning = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _scanError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Widget _statusRow(String label, bool? value) {
    final color = value == true
        ? Colors.greenAccent
        : value == false
            ? Colors.orangeAccent
            : Colors.white54;
    final text = value == true
        ? 'Reachable'
        : value == false
            ? 'Not confirmed'
            : 'Not tested';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(child: Text(label)),
        Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
      ]),
    );
  }

  Widget _protocolTile(String title, String status, String description,
      {bool supported = false}) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        supported ? Icons.verified_outlined : Icons.info_outline,
        color: supported ? Colors.greenAccent : Colors.orangeAccent,
      ),
      title: Text(title),
      subtitle: Text(description),
      trailing: Text(
        status,
        textAlign: TextAlign.end,
        style: TextStyle(
          fontSize: 10,
          color: supported ? Colors.greenAccent : Colors.orangeAccent,
        ),
      ),
      isThreeLine: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final connectionNames = _connectivity.isEmpty
        ? 'Haijatambuliwa'
        : _connectivity.map(_connectionName).toSet().join(', ');
    final openPorts = _scanResults.where((result) => result.open).toList();
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(children: [
                  Icon(Icons.network_check, size: 25),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ETUZA Network & ISP Lab',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                ]),
                const SizedBox(height: 6),
                const Text(
                  'Hutambua aina ya connection, hukagua ISP ya public IP na kupima DNS/TCP/TLS reachability kabla ya kupendekeza tunnel candidate.',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  const Expanded(child: Text('Network ya sasa', style: TextStyle(fontWeight: FontWeight.bold))),
                  IconButton(
                    onPressed: _loadingNetwork ? null : _refreshLocalNetwork,
                    icon: const Icon(Icons.refresh),
                  ),
                ]),
                Text(connectionNames),
                if (_localAddresses.isNotEmpty)
                  Text(
                    'Local IP: ${_localAddresses.join(', ')}',
                    style: const TextStyle(fontSize: 11, color: Colors.white60),
                  ),
                if (_networkError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: SelectableText(
                      _networkError!,
                      style: const TextStyle(color: Colors.orangeAccent),
                    ),
                  ),
                const Divider(height: 20),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _sharePublicIp,
                  onChanged: _lookingUpIsp
                      ? null
                      : (value) => setState(() => _sharePublicIp = value == true),
                  title: const Text('Naruhusu public IP lookup ili kutambua ISP', style: TextStyle(fontSize: 12)),
                  subtitle: const Text(
                    'Public IP itatumwa kwa ipwho.is. Taarifa hii inaweza kuonyesha VPN provider badala ya mobile ISP ikiwa VPN imewashwa.',
                    style: TextStyle(fontSize: 10),
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: !_sharePublicIp || _lookingUpIsp ? null : _lookupIsp,
                    icon: _lookingUpIsp
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.travel_explore),
                    label: Text(_lookingUpIsp ? 'Inatafuta ISP...' : 'Tambua ISP / ASN'),
                  ),
                ),
                if (_isp != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _isp!['isp']?.toString() ?? 'ISP unknown',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  Text('Public IP: ${_isp!['ip']}'),
                  if ((_isp!['asn']?.toString() ?? '').isNotEmpty)
                    Text('ASN: ${_isp!['asn']}'),
                  if ((_isp!['type']?.toString() ?? '').isNotEmpty)
                    Text('Connection type: ${_isp!['type']}'),
                  if ((_isp!['location']?.toString() ?? '').isNotEmpty)
                    Text('Approximate IP location: ${_isp!['location']}'),
                ],
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'ETUZA server profile advisor',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Inasoma server profiles zilizo enabled kutoka ETUZA website bila kupakua SSH passwords, private keys au UUID secrets. Inapima DNS UDP na SSH TCP kutoka kwenye mtandao huu.',
                  style: TextStyle(color: Colors.white70, fontSize: 11),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _loadingProfiles ? null : _loadServerProfiles,
                    icon: _loadingProfiles
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.cloud_download_outlined),
                    label: Text(_loadingProfiles
                        ? 'Inapakia profiles...'
                        : 'Pakia ETUZA server profiles'),
                  ),
                ),
                if (_serverProfiles.isNotEmpty) ...[
                  DropdownButtonFormField<String>(
                    value: _selectedProfileId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Chagua profile ya kuijaribu',
                      border: OutlineInputBorder(),
                    ),
                    items: _serverProfiles.map((profile) {
                      final id = profile['id']?.toString() ?? '';
                      final name = profile['name']?.toString() ?? 'ETUZA server';
                      final type = profile['tunnelType']?.toString() ?? 'unknown';
                      return DropdownMenuItem<String>(
                        value: id,
                        child: Text('$name • $type', overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: _applySelectedProfile,
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _testingProfiles ? null : _runProfileAdvisor,
                      icon: _testingProfiles
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.auto_awesome),
                      label: Text(_testingProfiles
                          ? 'Inapima profiles...'
                          : 'Pima na panga tunnel candidates'),
                    ),
                  ),
                ],
                if (_isp != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Network context: ${_isp!['isp']} • ASN ${_isp!['asn']}. Candidate order uses observed DNS/SSH success and latency, not ISP name alone.',
                      style: const TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                  ),
                if (_profileTestResults.isNotEmpty) ...[
                  const Divider(height: 20),
                  const Text(
                    'Matokeo na candidates',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  ..._profileTestResults.map((item) {
                    final name = item['name']?.toString() ?? 'ETUZA server';
                    final type = item['tunnelType']?.toString() ?? 'unknown';
                    final dns = item['dnsReachable'] == true;
                    final ssh = item['sshReachable'] == true;
                    final supported = item['engineSupported'] == true;
                    final candidate = dns && ssh && supported;
                    final status = candidate
                        ? 'CANDIDATE'
                        : (dns && ssh && !supported)
                            ? 'ENGINE HAIJAHAKIKISHWA'
                            : (dns || ssh)
                                ? 'PARTIAL'
                                : 'NO PATH';
                    final color = candidate
                        ? Colors.greenAccent
                        : (dns || ssh)
                            ? Colors.orangeAccent
                            : Colors.white60;
                    return Card(
                      child: ListTile(
                        onTap: () => _applySelectedProfile(item['id']?.toString()),
                        title: Text(name),
                        subtitle: Text(
                          '$type • DNS: ${dns ? 'OK ${item['dnsLatencyMs']}ms' : 'No'} • SSH: ${ssh ? 'OK ${item['sshLatencyMs']}ms' : 'No'}',
                        ),
                        trailing: Text(
                          status,
                          style: TextStyle(
                            color: color,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        isThreeLine: false,
                      ),
                    );
                  }),
                  const Text(
                    'CANDIDATE ina maana DNS na SSH ports zimejibu na type inalingana na engine ya sasa. Bado si uthibitisho wa DNSTT/Slipstream handshake wala kasi; fungua ETUZA Tunnel uunganishe na uthibitishe connection.',
                    style: TextStyle(color: Colors.orangeAccent, fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tunnel path tests',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Weka host na DNS resolver ya server yako. Kipimo kinaangalia DNS UDP, SSH TCP na TLS; hakiunganishi VPN wala hakithibitishi tunnel handshake.',
                  style: TextStyle(color: Colors.white70, fontSize: 11),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _host,
                  decoration: const InputDecoration(
                    labelText: 'Tunnel / SSH host',
                    hintText: 'ssh.example.com',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _resolver,
                  decoration: const InputDecoration(
                    labelText: 'DNS resolver IPv4',
                    hintText: '8.8.8.8',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: TextField(
                    controller: _sshPort,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'SSH port', border: OutlineInputBorder()),
                  )),
                  const SizedBox(width: 8),
                  Expanded(child: TextField(
                    controller: _tlsPort,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'TLS port', border: OutlineInputBorder()),
                  )),
                ]),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _testingTunnel ? null : _testTunnelPath,
                    icon: _testingTunnel
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.speed),
                    label: Text(_testingTunnel ? 'Inapima njia...' : 'Pima network path'),
                  ),
                ),
                if (_dnsReachable != null || _sshReachable != null || _tlsReachable != null) ...[
                  const Divider(height: 20),
                  _statusRow('DNS UDP / 53', _dnsReachable),
                  _statusRow('SSH TCP / ${_sshPort.text}', _sshReachable),
                  _statusRow('TLS / ${_tlsPort.text}', _tlsReachable),
                ],
                if (_testMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: SelectableText(_testMessage!),
                  ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Authorized TCP port scanner',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Huchunguza host moja tu, ports zisizozidi 64, kwa TCP connect scan. Haina stealth scan, subnet sweep au exploit.',
                  style: TextStyle(color: Colors.white70, fontSize: 11),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _scanPorts,
                  decoration: const InputDecoration(
                    labelText: 'Ports',
                    hintText: '22,53,80,443 au 8000-8010',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _scope,
                  decoration: const InputDecoration(
                    labelText: 'Asset / scope uliyoidhinishwa',
                    hintText: 'Mfano: VPS yangu ya ETUZA',
                    border: OutlineInputBorder(),
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _authorizedScope,
                  onChanged: _scanning
                      ? null
                      : (value) => setState(() => _authorizedScope = value == true),
                  title: const Text(
                    'Nina umiliki au ruhusa ya kupima host hii',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _scanning ? null : _runPortScan,
                    icon: _scanning
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.radar),
                    label: Text(_scanning ? 'Inachunguza ports...' : 'Anza port scan'),
                  ),
                ),
                if (_scanError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_scanError!, style: const TextStyle(color: Colors.orangeAccent)),
                  ),
                if (_scanResults.isNotEmpty) ...[
                  const Divider(height: 20),
                  Text(
                    'Open: ${openPorts.length} / ${_scanResults.length}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  ..._scanResults.map((item) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          item.open ? Icons.lock_open : Icons.help_outline,
                          color: item.open ? Colors.greenAccent : Colors.white54,
                        ),
                        title: Text('TCP ${item.port}'),
                        trailing: Text(
                          item.open ? 'OPEN' : 'CLOSED / FILTERED',
                          style: TextStyle(
                            color: item.open ? Colors.greenAccent : Colors.white60,
                            fontSize: 11,
                          ),
                        ),
                      )),
                  const Text(
                    'CLOSED / FILTERED inamaanisha connection haikufanikiwa; kipimo hiki hakiwezi kutofautisha firewall drop na port iliyofungwa.',
                    style: TextStyle(color: Colors.white60, fontSize: 10),
                  ),
                ],
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tunnel protocol map',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                _protocolTile(
                  'DNSTT + SSH',
                  'ENGINE SUPPORTED',
                  'Inatumia DNS-over-UDP na SSH. Network probes hapa ni za awali; native DNSTT handshake inathibitishwa na ETUZA Tunnel app.',
                  supported: true,
                ),
                _protocolTile(
                  'Slipstream + SSH',
                  'ENGINE SUPPORTED',
                  'Inatumia DNS-over-QUIC/Slipstream na SSH. Inahitaji Slipstream client na server profile sahihi.',
                  supported: true,
                ),
                _protocolTile(
                  'Slow DNS + VLESS / WebSocket / TLS',
                  'NOT VERIFIED HERE',
                  'Profile format ipo kwenye website, lakini native Android engine niliyoikagua haijathibitishwa kuiendesha.',
                ),
                _protocolTile(
                  'WireGuard, OpenVPN, IPsec / IKEv2, L2TP/IPsec',
                  'NOT IN CURRENT ENGINE',
                  'Hizi zinahitaji native engines na profiles zake; hazijathibitishwa ndani ya ETUZA Tunnel Android niliyoikagua.',
                ),
                _protocolTile(
                  'Shadowsocks, Trojan, VMess, VLESS / WebSocket / gRPC',
                  'NOT IN CURRENT ENGINE',
                  'Hizi ni protocol candidates. VLESS profile ya website pekee haithibitishi kuwa mobile client ina engine ya kuunganisha.',
                ),
                _protocolTile(
                  'Hysteria2, TUIC, HTTP CONNECT, SOCKS5, SSH-over-TLS / WebSocket',
                  'NOT IN CURRENT ENGINE',
                  'Hizi zinahitaji implementation tofauti. SOCKS5 proxy support haimaanishi kuwa protocol hii ni full VPN tunnel.',
                ),
                const Text(
                  'ISP name peke yake haiwezi kuamua tunnel itakayofanya kazi. Chaguo bora linahitaji kupima server endpoint halisi na baadaye kuthibitisha handshake, latency, throughput na stability ndani ya VPN app.',
                  style: TextStyle(color: Colors.orangeAccent, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
