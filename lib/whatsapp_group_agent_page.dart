// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';

/// Safe local preview for the WhatsApp Group Agent.
/// It never connects to WhatsApp or performs network/group mutations.
class WhatsAppGroupAgentPage extends StatefulWidget {
  const WhatsAppGroupAgentPage({super.key});
  @override
  State<WhatsAppGroupAgentPage> createState() => _WhatsAppGroupAgentPageState();
}

class _WhatsAppGroupAgentPageState extends State<WhatsAppGroupAgentPage> {
  bool emergencyStop = false;
  bool autoDetectEvents = true;
  bool requireApproval = true;
  bool adminsOnlyMessages = false;
  bool adminsOnlyInfo = true;
  int tab = 0;
  final groups = <String>['Mfano: ETUZA Community'];
  final pending = <String>[];
  final logs = <String>['Agent imefunguliwa katika Demo mode. Hakuna WhatsApp iliyounganishwa.'];

  void log(String value) => setState(() => logs.insert(0, value));

  Future<void> addDemoGroup() async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ongeza kundi la majaribio'),
        content: TextField(controller: controller, autofocus: true, decoration: const InputDecoration(labelText: 'Jina la kundi')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Ghairi')),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: const Text('Ongeza')),
        ],
      ),
    );
    if (value != null && value.isNotEmpty && mounted) {
      setState(() => groups.add(value));
      log('Kundi la majaribio limeongezwa: $value');
    }
  }

  void queueAction(String action) {
    if (emergencyStop) {
      log('IMEZUIWA: Emergency Stop imewashwa ($action).');
      return;
    }
    setState(() => pending.add(action));
    log('Ombi limewekwa Pending Approval: $action');
  }

  void decide(int index, bool approve) {
    final action = pending.removeAt(index);
    log(approve ? 'Demo: ombi limeidhinishwa lakini halijatumwa WhatsApp: $action' : 'Ombi limekataliwa: $action');
  }

  @override
  Widget build(BuildContext context) {
    final pages = [_groupsTab(), _rulesTab(), _approvalsTab(), _logsTab()];
    return Scaffold(
      appBar: AppBar(
        title: const Text('WhatsApp Group Agent', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: emergencyStop ? 'Zima Emergency Stop' : 'Washa Emergency Stop',
            onPressed: () {
              setState(() => emergencyStop = !emergencyStop);
              log(emergencyStop ? 'Emergency Stop imewashwa.' : 'Emergency Stop imezimwa.');
            },
            icon: Icon(Icons.power_settings_new, color: emergencyStop ? Colors.redAccent : Colors.greenAccent),
          ),
        ],
      ),
      body: Column(children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(14, 4, 14, 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFF332719), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.orangeAccent.withValues(alpha: .5))),
          child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.science_outlined, color: Colors.orangeAccent),
            SizedBox(width: 9),
            Expanded(child: Text('DEMO MODE — WhatsApp haijaunganishwa. Unachofanya hapa ni majaribio ya ndani tu; hakuna kundi au mwanachama halisi anayebadilishwa.', style: TextStyle(fontSize: 12, height: 1.4))),
          ]),
        ),
        if (emergencyStop)
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Chip(avatar: Icon(Icons.pause_circle, color: Colors.redAccent), label: Text('EMERGENCY STOP: ON'))),
        Expanded(child: pages[tab]),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (value) => setState(() => tab = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.groups_outlined), label: 'Makundi'),
          NavigationDestination(icon: Icon(Icons.tune), label: 'Sheria'),
          NavigationDestination(icon: Icon(Icons.fact_check_outlined), label: 'Idhini'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Logs'),
        ],
      ),
    );
  }

  Widget _groupsTab() => ListView(padding: const EdgeInsets.all(16), children: [
    Row(children: [const Expanded(child: Text('Makundi yanayofuatiliwa', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))), IconButton(onPressed: addDemoGroup, icon: const Icon(Icons.add_circle_outline))]),
    const SizedBox(height: 8),
    ...groups.map((group) => Card(
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.groups)),
        title: Text(group),
        subtitle: const Text('Demo group • si WhatsApp halisi'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => log('Kundi limechaguliwa kwenye Demo: $group'),
      ),
    )),
    const SizedBox(height: 14),
    const Text('Vitendo vya kujaribu', style: TextStyle(fontWeight: FontWeight.bold)),
    const SizedBox(height: 8),
    Wrap(spacing: 8, runSpacing: 8, children: [
      _actionButton('Badili jina', Icons.edit, () => queueAction('Badili jina la kundi')),
      _actionButton('Badili maelezo', Icons.description_outlined, () => queueAction('Badili maelezo ya kundi')),
      _actionButton('Funga ujumbe kwa admins', Icons.lock_outline, () => queueAction('Admins pekee watume ujumbe')),
      _actionButton('Ruhusu ujumbe wote', Icons.lock_open, () => queueAction('Ruhusu wanachama wote kutuma ujumbe')),
      _actionButton('Ondoa mwanachama', Icons.person_remove_outlined, () => queueAction('Ondoa mwanachama (demo)')),
      _actionButton('Ongeza mwanachama', Icons.person_add_alt, () => queueAction('Jaribu direct-add (demo; hakuna invite link)')),
    ]),
    const SizedBox(height: 12),
    const Text('Kabla ya live mode: akaunti itaunganishwa, makundi yanayopatikana yatapakiwa, na nafasi ya admin itathibitishwa. Bot haiwezi kujipandisha kuwa admin.', style: TextStyle(color: Colors.white60, fontSize: 12, height: 1.4)),
  ]);

  Widget _rulesTab() => ListView(padding: const EdgeInsets.all(16), children: [
    const Text('Sheria za agent', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
    SwitchListTile(title: const Text('Tambua kuingia/kutoka kwa wanachama'), subtitle: const Text('Hufanya kazi tu baada ya live event connection.'), value: autoDetectEvents, onChanged: (v) { setState(() => autoDetectEvents = v); log('Member event detection: $v'); }),
    SwitchListTile(title: const Text('Idhini kabla ya mabadiliko'), subtitle: const Text('Inapendekezwa ibaki ON.'), value: requireApproval, onChanged: (v) { setState(() => requireApproval = v); log('Owner approval: $v'); }),
    SwitchListTile(title: const Text('Admins pekee watume ujumbe'), value: adminsOnlyMessages, onChanged: (v) { setState(() => adminsOnlyMessages = v); queueAction(v ? 'Weka admins pekee kutuma ujumbe' : 'Ruhusu wote kutuma ujumbe'); }),
    SwitchListTile(title: const Text('Admins pekee wahariri taarifa za kundi'), value: adminsOnlyInfo, onChanged: (v) { setState(() => adminsOnlyInfo = v); queueAction(v ? 'Admins pekee wahariri taarifa' : 'Ruhusu wote kuhariri taarifa'); }),
    const Divider(),
    const ListTile(leading: Icon(Icons.privacy_tip_outlined), title: Text('Faragha ya kuongeza washiriki'), subtitle: Text('Direct-add pekee. WhatsApp ikikataa kwa sababu ya privacy, mwanachama anarukwa. Hakuna invitation links zinazotengenezwa au kutumwa.')),
    const ListTile(leading: Icon(Icons.admin_panel_settings_outlined), title: Text('Uthibitishaji wa admin'), subtitle: Text('Vitendo vya admin vitafunguliwa tu baada ya live metadata kuthibitisha akaunti ni admin wa kundi.')),
  ]);

  Widget _approvalsTab() => pending.isEmpty
      ? const Center(child: Text('Hakuna maombi yanayosubiri idhini.'))
      : ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: pending.length,
          itemBuilder: (context, index) => Card(
            child: ListTile(
              title: Text(pending[index]),
              subtitle: const Text('Demo request • hakuna kitendo cha WhatsApp'),
              trailing: Wrap(spacing: 2, children: [
                IconButton(tooltip: 'Idhinisha demo', onPressed: () => decide(index, true), icon: const Icon(Icons.check_circle_outline, color: Colors.greenAccent)),
                IconButton(tooltip: 'Kataa', onPressed: () => decide(index, false), icon: const Icon(Icons.cancel_outlined, color: Colors.redAccent)),
              ]),
            ),
          ),
        );

  Widget _logsTab() => ListView.builder(
    padding: const EdgeInsets.all(16),
    itemCount: logs.length,
    itemBuilder: (context, index) => ListTile(dense: true, leading: const Icon(Icons.history, size: 18), title: Text(logs[index], style: const TextStyle(fontSize: 12))),
  );

  Widget _actionButton(String label, IconData icon, VoidCallback action) => OutlinedButton.icon(onPressed: action, icon: Icon(icon, size: 17), label: Text(label));
}
