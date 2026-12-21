// ignore_for_file: deprecated_member_use, prefer_interpolation_to_compose_strings

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'agent_tools_page.dart';
import 'telegram_account_tools_page.dart';
import 'whatsapp_group_agent_page.dart';

const _telegramAuthEndpoint =
    'https://etuza-tunnel-plus-web-etuzakis-projects.vercel.app/api/telegram-auth';

class ConnectorsPage extends StatelessWidget {
  const ConnectorsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Connectors',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF151B2B),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF303A54)),
            ),
            child: const Row(
              children: [
                Icon(Icons.hub_outlined,
                    color: Color(0xFF9A91FF), size: 30),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Unganisha akaunti zako',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16)),
                      SizedBox(height: 4),
                      Text(
                        'Hapa unaunganisha akaunti zako halisi. Telegram ni personal session ya namba yako; WhatsApp ni linked-device connection.',
                        style: TextStyle(
                            color: Colors.white60,
                            fontSize: 12,
                            height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text('Messaging accounts',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const _TelegramAccountConnector(),
          const SizedBox(height: 10),
          _ConnectorCard(
            icon: Icons.qr_code_2_rounded,
            iconColor: const Color(0xFF53D18C),
            title: 'WhatsApp Linked Device',
            subtitle:
                'Hii ni akaunti yako ya kawaida kupitia WhatsApp Linked Devices. Fungua ukurasa wa QR pairing, scan ndani ya WhatsApp, kisha chagua makundi uliyopo. Group actions zinahitaji approval na uthibitisho wa admin.',
            status: 'Live QR pairing • encrypted session • reconnect',
            buttonText: 'Fungua WhatsApp Agent',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const WhatsAppGroupAgentPage(),
            )),
          ),
          const SizedBox(height: 20),
          const Text('Tool calling & web search',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          _ConnectorCard(
            icon: Icons.travel_explore_rounded,
            iconColor: const Color(0xFF73B7FF),
            title: 'Website Search & Research',
            subtitle:
                'Tafuta tovuti, habari mpya, scrape webpage na fanya research. ETUZA AI hutafuta tool inayofaa kwenye katalogi ya Composio.',
            status: 'SERPER • FIRECRAWL • EXA + 2,000+ integrations',
            buttonText: 'Fungua Web Search',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const AgentToolsPage(
                initialQuery:
                    'Search the public web for the latest information and return relevant results with titles, URLs, snippets and dates. Discover a suitable available search provider such as Exa, Tavily, Firecrawl or SerpAPI. Also find news search and webpage scraping tools.',
              ),
            )),
          ),
          const SizedBox(height: 10),
          _ConnectorCard(
            icon: Icons.build_circle_outlined,
            iconColor: const Color(0xFFB7A7FF),
            title: 'Universal API Tools',
            subtitle:
                'Tafuta tool kwa kazi unayotaka. Schemas na actions hupakiwa pale zinapohitajika, badala ya kupakia maelfu ya definitions kwenye simu.',
            status: 'Dynamic tool discovery • Composio',
            buttonText: 'Fungua ETUZA Tools',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const AgentToolsPage(),
            )),
          ),
          const SizedBox(height: 12),
          const Text(
            'Telegram account session iliyopo kwenye website ya ETUZA HUB ndiyo inatumiwa hapa pia. Ukichagua Disconnect, Telegram itaondolewa pia kwenye ETUZA HUB na Telegram channel imports zitasimama. WhatsApp QR pairing inaweza kutumia Vercel WebSocket; kwa Hobby kila connection ina maximum duration ya dakika 5, kwa hiyo client itahitaji reconnect na auth state iliyosimbwa ihifadhiwe kwa usalama.',
            style: TextStyle(
                color: Colors.white54, fontSize: 11, height: 1.45),
          ),
        ],
      ),
    );
  }
}

class _TelegramAccountConnector extends StatefulWidget {
  const _TelegramAccountConnector();

  @override
  State<_TelegramAccountConnector> createState() =>
      _TelegramAccountConnectorState();
}

class _TelegramAccountConnectorState extends State<_TelegramAccountConnector> {
  final emailController = TextEditingController();
  final adminPasswordController = TextEditingController();
  final phoneController = TextEditingController();
  final codeController = TextEditingController();
  final twoStepController = TextEditingController();

  bool loading = false;
  bool adminRequired = false;
  String? error;
  String? notice;
  Map<String, dynamic> account = const {};

  bool get isAdmin =>
      Supabase.instance.client.auth.currentUser?.appMetadata['role'] ==
      'admin';

  String get status => account['status']?.toString() ?? 'not_configured';

  String get accountLabel {
    final username = account['telegramUsername']?.toString();
    if (username != null && username.isNotEmpty) return '@' + username;
    final displayName = account['displayName']?.toString();
    if (displayName != null && displayName.isNotEmpty) return displayName;
    return account['phoneMask']?.toString() ?? 'Telegram account';
  }

  @override
  void initState() {
    super.initState();
    adminRequired = !isAdmin;
    if (!adminRequired) _loadStatus();
  }

  @override
  void dispose() {
    emailController.dispose();
    adminPasswordController.dispose();
    phoneController.dispose();
    codeController.dispose();
    twoStepController.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _request({
    required String method,
    Map<String, dynamic> body = const {},
  }) async {
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) {
      throw Exception('Ingia kwanza kwenye akaunti ya admin ya ETUZA.');
    }
    final client = HttpClient();
    try {
      final uri = Uri.parse(_telegramAuthEndpoint);
      final request =
          method == 'GET' ? await client.getUrl(uri) : await client.postUrl(uri);
      request.headers.set(
          HttpHeaders.authorizationHeader, 'Bearer ' + session.accessToken);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (method != 'GET') {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }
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

  Future<void> _signInAdmin() async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
      notice = null;
    });
    try {
      final response =
          await Supabase.instance.client.auth.signInWithPassword(
        email: emailController.text.trim(),
        password: adminPasswordController.text,
      );
      if (response.user?.appMetadata['role'] != 'admin') {
        await Supabase.instance.client.auth.signOut();
        await Supabase.instance.client.auth.signInAnonymously();
        throw Exception(
            'Akaunti hii si admin wa ETUZA. Tumia akaunti yenye admin role.');
      }
      adminPasswordController.clear();
      if (!mounted) return;
      setState(() {
        adminRequired = false;
        notice = 'Admin login imekubaliwa.';
      });
      await _loadStatus();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _loadStatus() async {
    if (!isAdmin) {
      if (mounted) setState(() => adminRequired = true);
      return;
    }
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await _request(method: 'GET');
      if (!mounted) return;
      setState(() {
        account = result;
        loading = false;
        adminRequired = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _sendCode() async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
      notice = null;
    });
    try {
      final result = await _request(
        method: 'POST',
        body: {
          'action': 'sendCode',
          'phone': phoneController.text.trim(),
        },
      );
      if (!mounted) return;
      setState(() {
        account = {...account, ...result};
        loading = false;
        notice = result['codeDelivery'] == 'telegram_app'
            ? 'Telegram imetuma login code ndani ya Telegram app.'
            : 'Telegram imetuma login code.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _verifyCode() async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
      notice = null;
    });
    try {
      final result = await _request(
        method: 'POST',
        body: {
          'action': 'verifyCode',
          'code': codeController.text.trim(),
        },
      );
      if (!mounted) return;
      setState(() {
        account = {...account, ...result};
        loading = false;
        notice = result['needsPassword'] == true
            ? 'Telegram inahitaji 2-Step Verification password.'
            : 'Telegram account imeunganishwa.';
      });
      if (result['status'] == 'connected') codeController.clear();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _verifyTwoStepPassword() async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
      notice = null;
    });
    try {
      final result = await _request(
        method: 'POST',
        body: {
          'action': 'verifyPassword',
          'password': twoStepController.text,
        },
      );
      if (!mounted) return;
      twoStepController.clear();
      setState(() {
        account = {...account, ...result};
        loading = false;
        notice = 'Telegram account imeunganishwa kikamilifu.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _disconnect() async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Disconnect Telegram?'),
        content: const Text(
          'Telegram session hii inashirikiwa na ETUZA HUB. Ukiendelea, uta-logout pia Telegram kwenye ETUZA HUB na channel imports zitasimama. Una uhakika?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Ghairi'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    setState(() {
      loading = true;
      error = null;
      notice = null;
    });
    try {
      final result = await _request(
        method: 'POST',
        body: {'action': 'disconnect'},
      );
      if (!mounted) return;
      setState(() {
        account = {...account, ...result};
        loading = false;
        notice = 'Telegram session imekatishwa.';
        codeController.clear();
        twoStepController.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    String? hint,
    bool password = false,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      obscureText: password,
      keyboardType: keyboardType,
      autocorrect: false,
      enableSuggestions: !password,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: const Color(0xFF0D1424),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Widget _button(String label, VoidCallback? action, {bool filled = true}) {
    return SizedBox(
      width: double.infinity,
      child: filled
          ? FilledButton(
              onPressed: loading ? null : action,
              child: Text(loading ? 'Inachakata...' : label),
            )
          : OutlinedButton(
              onPressed: loading ? null : action,
              child: Text(label),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final connected = status == 'connected';
    return Card(
      color: const Color(0xFF151B2B),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const CircleAvatar(
                  backgroundColor: Color(0xFF17334B),
                  child: Icon(Icons.send_rounded, color: Color(0xFF54B7E8)),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('Telegram Personal Account',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                ),
                if (connected)
                  const Chip(
                    avatar: Icon(Icons.check_circle,
                        size: 15, color: Colors.greenAccent),
                    label: Text('Connected'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              connected
                  ? 'Imeunganishwa kama ' + accountLabel
                  : 'Ingia kwa namba yako ya Telegram. Code itatumwa Telegram app au SMS, kisha weka 2-Step Verification ikihitajika.',
              style: const TextStyle(
                  color: Colors.white70, fontSize: 12, height: 1.4),
            ),
            if (adminRequired) ...[
              const SizedBox(height: 12),
              const Text(
                'Admin login inahitajika ili kutumia Telegram session iliyo hifadhiwa kwenye ETUZA HUB.',
                style: TextStyle(color: Colors.orangeAccent, fontSize: 12),
              ),
              const SizedBox(height: 10),
              _field(
                controller: emailController,
                label: 'Admin email',
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 8),
              _field(
                controller: adminPasswordController,
                label: 'Admin password',
                password: true,
              ),
              const SizedBox(height: 8),
              _button('Ingia kama admin', _signInAdmin),
            ] else if (connected) ...[
              const SizedBox(height: 12),
              _button(
                'Fungua Telegram Tools',
                () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const TelegramAccountToolsPage(),
                )),
              ),
              const SizedBox(height: 5),
              _button('Disconnect Telegram', _disconnect, filled: false),
            ] else if (status == 'password_required') ...[
              const SizedBox(height: 12),
              _field(
                controller: twoStepController,
                label: 'Telegram 2-Step Verification password',
                password: true,
              ),
              const SizedBox(height: 8),
              _button('Thibitisha password', _verifyTwoStepPassword),
            ] else if (status == 'code_sent') ...[
              const SizedBox(height: 12),
              Text(
                'Code imetumwa kwa ' +
                    (account['phoneMask']?.toString() ?? 'namba yako') +
                    '.',
                style: const TextStyle(
                    color: Colors.lightBlueAccent, fontSize: 12),
              ),
              const SizedBox(height: 8),
              _field(
                controller: codeController,
                label: 'Telegram login code',
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 8),
              _button('Thibitisha code', _verifyCode),
              const SizedBox(height: 6),
              _button('Tuma code nyingine', _sendCode, filled: false),
            ] else ...[
              if (account['configured'] != true)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                    'API ID/API HASH za Telegram hazijawekwa. Zihifadhi kwanza kwenye ETUZA HUB → Telegram Account settings.',
                    style:
                        TextStyle(color: Colors.orangeAccent, fontSize: 12),
                  ),
                ),
              _field(
                controller: phoneController,
                label: 'Namba ya Telegram',
                hint: '+2557XXXXXXXX',
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 8),
              _button(
                'Tuma login code',
                account['configured'] == true ? _sendCode : null,
              ),
            ],
            if (loading) ...[
              const SizedBox(height: 8),
              const LinearProgressIndicator(minHeight: 2),
            ],
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(error!,
                  style:
                      const TextStyle(color: Colors.orangeAccent, fontSize: 12)),
            ],
            if (notice != null) ...[
              const SizedBox(height: 8),
              Text(notice!,
                  style:
                      const TextStyle(color: Colors.lightBlueAccent, fontSize: 12)),
            ],
          ],
        ),
      ),
    );
  }
}

class _ConnectorCard extends StatelessWidget {
  const _ConnectorCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.status,
    required this.buttonText,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final String status;
  final String buttonText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        color: const Color(0xFF151B2B),
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: iconColor.withValues(alpha: .14),
                    child: Icon(icon, color: iconColor),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(title,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Text(subtitle,
                  style: const TextStyle(
                      color: Colors.white70, fontSize: 12, height: 1.4)),
              const SizedBox(height: 8),
              Text(status,
                  style: TextStyle(
                      color: iconColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonal(
                  onPressed: onTap,
                  child: Text(buttonText),
                ),
              ),
            ],
          ),
        ),
      );
}
