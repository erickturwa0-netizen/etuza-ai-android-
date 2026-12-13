// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'update_service.dart';

class EtuzaUpdateDialog {
  static Future<void> show(BuildContext context, EtuzaUpdateInfo update) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RequiredUpdateDialog(update: update),
    );
  }
}

class _RequiredUpdateDialog extends StatefulWidget {
  const _RequiredUpdateDialog({required this.update});
  final EtuzaUpdateInfo update;
  @override
  State<_RequiredUpdateDialog> createState() => _RequiredUpdateDialogState();
}

class _RequiredUpdateDialogState extends State<_RequiredUpdateDialog> {
  bool installing = false;
  int percent = 0;
  String stage = 'Update mpya inahitajika.';
  String? error;

  Future<void> startUpdate() async {
    if (installing) return;
    setState(() { installing = true; percent = 0; error = null; });
    try {
      final launched = await EtuzaUpdateService.installLatest(
        widget.update,
        onProgress: (nextStage, value) {
          if (mounted) {
            setState(() { stage = nextStage; percent = value; });
          }
        },
      );
      if (!launched && mounted) {
        setState(() {
          installing = false;
          stage = 'Ruhusu ETUZA AI kusakinisha programu kutoka chanzo hiki kwenye Android Settings, kisha bonyeza Update Now tena.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          installing = false;
          error = 'Update imeshindikana: $e';
          stage = 'Tafadhali jaribu tena.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final update = widget.update;
    return PopScope(
      canPop: false,
      child: AlertDialog(
        title: const Row(children: [
          Icon(Icons.system_update_alt, color: Color(0xFF8F86FF)),
          SizedBox(width: 10),
          Expanded(child: Text('Update Inahitajika')),
        ]),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('ETUZA AI ${update.latestVersion} inapatikana. Lazima usasishe kabla ya kuendelea kutumia app.'),
              const SizedBox(height: 10),
              if (update.releaseNotes.trim().isNotEmpty)
                Text(update.releaseNotes, maxLines: 5, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 18),
              Text(stage, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: installing ? percent / 100 : 0),
              const SizedBox(height: 6),
              Align(alignment: Alignment.centerRight, child: Text('$percent%')),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!, style: const TextStyle(color: Colors.redAccent)),
              ],
            ]),
          ),
        ),
        actions: [
          TextButton(
            onPressed: installing ? null : () => launchUrl(Uri.parse(update.releaseUrl), mode: LaunchMode.externalApplication),
            child: const Text('Release Notes'),
          ),
          FilledButton(
            onPressed: installing ? null : startUpdate,
            child: Text(installing ? 'INAENDELEA…' : 'UPDATE NOW'),
          ),
        ],
      ),
    );
  }
}

class EtuzaProfilePage extends StatefulWidget {
  const EtuzaProfilePage({super.key});
  @override
  State<EtuzaProfilePage> createState() => _EtuzaProfilePageState();
}

class _EtuzaProfilePageState extends State<EtuzaProfilePage> {
  String version = '...';
  bool checking = false;
  String message = 'Angalia matoleo mapya ya ETUZA AI.';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await EtuzaUpdateService.checkLatest();
      if (mounted) {
        setState(() => version = info?.currentVersion ?? 'Unknown');
      }
    } catch (_) {
      if (mounted) {
        setState(() => version = 'Unknown');
      }
    }
  }

  Future<void> checkUpdate() async {
    if (checking) return;
    setState(() { checking = true; message = 'Inakagua update...'; });
    try {
      final update = await EtuzaUpdateService.checkLatest();
      if (!mounted) return;
      if (update == null || !update.isRequired) {
        setState(() => message = 'Unatumia toleo jipya zaidi la ETUZA AI.');
      } else {
        setState(() => message = 'Toleo ${update.latestVersion} linapatikana. Update ni lazima.');
        await EtuzaUpdateDialog.show(context, update);
      }
    } catch (e) {
      if (mounted) {
        setState(() => message = 'Imeshindikana kuangalia update: $e');
      }
    } finally {
      if (mounted) {
        setState(() => checking = false);
      }
    }
  }

  Future<void> openRelease() async {
    await launchUrl(Uri.parse('https://github.com/erickturwa0-netizen/etuza-ai-android-/releases'), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Profile')),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      const SizedBox(height: 16),
      const CircleAvatar(radius: 42, backgroundColor: Color(0xFF5148C9), child: Icon(Icons.auto_awesome, size: 40, color: Colors.white)),
      const SizedBox(height: 14),
      const Center(child: Text('ETUZA AI', style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold))),
      Center(child: Text('Version $version', style: const TextStyle(color: Colors.white60))),
      const SizedBox(height: 28),
      FilledButton.icon(
        onPressed: openRelease,
        icon: const Icon(Icons.open_in_new),
        label: const Text('CHECK OUR RELEASE'),
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: checking ? null : checkUpdate,
        icon: checking ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.system_update_alt),
        label: const Text('CHECK FOR UPDATE'),
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
      ),
      const SizedBox(height: 14),
      Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
    ]),
  );
}
