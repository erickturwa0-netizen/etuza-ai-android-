import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

const _repo = 'erickturwa0-netizen/etuza-ai-android-';
const _releaseApi = 'https://api.github.com/repos/$_repo/releases/latest';
const _releasePage = 'https://github.com/$_repo/releases';

class EtuzaUpdateInfo {
  const EtuzaUpdateInfo({required this.currentVersion, required this.latestVersion, required this.releaseUrl, required this.releaseNotes, required this.apkUrl, required this.deltaUrl});
  final String currentVersion, latestVersion, releaseUrl, releaseNotes, apkUrl;
  final String? deltaUrl;
  bool get isRequired => _compareVersions(latestVersion, currentVersion) > 0;
}

int _compareVersions(String a, String b) {
  final aa = a.replaceFirst(RegExp(r'^[vV]'), '').split('.').map((e) => int.tryParse(e) ?? 0).toList();
  final bb = b.replaceFirst(RegExp(r'^[vV]'), '').split('.').map((e) => int.tryParse(e) ?? 0).toList();
  for (var i = 0; i < (aa.length > bb.length ? aa.length : bb.length); i++) {
    final x = i < aa.length ? aa[i] : 0, y = i < bb.length ? bb[i] : 0;
    if (x != y) return x.compareTo(y);
  }
  return 0;
}

class EtuzaUpdateService {
  static const _channel = MethodChannel('etuza.ai/updater');

  static Future<EtuzaUpdateInfo?> checkLatest() async {
    final info = await PackageInfo.fromPlatform();
    final client = HttpClient();
    try {
      final request = await client.getUrl(Uri.parse(_releaseApi));
      request.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      request.headers.set(HttpHeaders.userAgentHeader, 'ETUZA-AI-Android');
      final response = await request.close();
      if (response.statusCode != 200) throw HttpException('GitHub release check failed (${response.statusCode})');
      final data = jsonDecode(await response.transform(utf8.decoder).join()) as Map<String, dynamic>;
      final assets = (data['assets'] as List? ?? const []).whereType<Map<String, dynamic>>().toList();
      String? assetUrl(String name) {
        for (final asset in assets) {
          if (asset['name'] == name) return asset['browser_download_url'] as String?;
        }
        return null;
      }
      final latest = (data['tag_name'] ?? '').toString().replaceFirst(RegExp(r'^[vV]'), '');
      final apk = assetUrl('app-release.apk');
      if (latest.isEmpty || apk == null) throw const FormatException('Release haijakamilika: APK haipo.');
      return EtuzaUpdateInfo(
        currentVersion: info.version, latestVersion: latest,
        releaseUrl: (data['html_url'] ?? _releasePage).toString(),
        releaseNotes: (data['body'] ?? 'Maboresho ya ETUZA AI.').toString(),
        apkUrl: apk, deltaUrl: assetUrl('app-release-delta.etp'),
      );
    } finally { client.close(force: true); }
  }

  static Future<bool> installLatest(EtuzaUpdateInfo update, {required void Function(String stage, int percent) onProgress}) async {
    final temp = await getTemporaryDirectory();
    final patchFile = File('${temp.path}/etuza-update.etp');
    final apkFile = File('${temp.path}/etuza-update.apk');
    var installedFromPatch = false;
    if (update.deltaUrl != null) {
      try {
        onProgress('Inapakua Delta Patch', 0);
        await _download(update.deltaUrl!, patchFile, (p) => onProgress('Inapakua Delta Patch', p));
        onProgress('Inafanyia kazi Delta Patch', 0);
        await _applyPatch(patchFile, apkFile, (p) => onProgress('Inafanyia kazi Delta Patch', p));
        installedFromPatch = true;
      } catch (_) {
        if (await apkFile.exists()) await apkFile.delete();
        onProgress('Patch haikufanikiwa. Inapakua APK kamili', 0);
      }
    }
    if (!installedFromPatch) await _download(update.apkUrl, apkFile, (p) => onProgress('Inapakua APK kamili', p));
    onProgress('Inafungua kisakinishi cha Android', 100);
    return (await _channel.invokeMethod<bool>('installApk', {'path': apkFile.path})) ?? false;
  }

  static Future<void> _download(String url, File destination, void Function(int) onProgress) async {
    final client = HttpClient();
    try {
      final request = await client.getUrl(Uri.parse(url));
      request.headers.set(HttpHeaders.userAgentHeader, 'ETUZA-AI-Android');
      final response = await request.close();
      if (response.statusCode != 200) throw HttpException('Download failed (${response.statusCode})');
      final total = response.contentLength;
      var received = 0;
      final sink = destination.openWrite();
      try {
        await for (final chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          onProgress(total > 0 ? (received * 100 / total).floor().clamp(0, 100).toInt() : 0);
        }
      } finally { await sink.close(); }
      if (received == 0) throw const FormatException('APK/patch tupu.');
      onProgress(100);
    } finally { client.close(force: true); }
  }

  static Future<void> _applyPatch(File patchFile, File outputFile, void Function(int) onProgress) async {
    final patch = await patchFile.readAsBytes();
    if (patch.length < 76 || ascii.decode(patch.sublist(0, 4)) != 'ETP1') throw const FormatException('Delta Patch format si sahihi.');
    final header = ByteData.sublistView(patch);
    final targetSize = header.getUint64(4, Endian.big);
    final expectedBaseHash = patch.sublist(12, 44), expectedTargetHash = patch.sublist(44, 76);
    final basePath = await _channel.invokeMethod<String>('getBaseApkPath');
    if (basePath == null || basePath.isEmpty) throw const FormatException('APK ya sasa haijapatikana.');
    final base = await File(basePath).readAsBytes();
    if (!_sameBytes(sha256.convert(base).bytes, expectedBaseHash)) throw const FormatException('Patch hii si ya toleo lililosakinishwa.');
    final jsonBytes = ZLibDecoder().convert(patch.sublist(76));
    final operations = jsonDecode(utf8.decode(jsonBytes)) as List;
    final output = BytesBuilder(copy: false);
    var written = 0;
    for (final item in operations) {
      final op = item as List;
      if (op[0] == 'c') {
        final offset = op[1] as int, length = op[2] as int;
        if (offset < 0 || length < 0 || offset + length > base.length) throw const FormatException('Delta copy range si sahihi.');
        output.add(base.sublist(offset, offset + length)); written += length;
      } else if (op[0] == 'd') {
        final data = ZLibDecoder().convert(base64Decode(op[1] as String));
        output.add(data); written += data.length;
      } else { throw const FormatException('Delta operation haitambuliki.'); }
      onProgress(targetSize > 0 ? (written * 100 / targetSize).floor().clamp(0, 100).toInt() : 0);
      await Future<void>.delayed(Duration.zero);
    }
    final result = output.takeBytes();
    if (result.length != targetSize || !_sameBytes(sha256.convert(result).bytes, expectedTargetHash)) throw const FormatException('Uhakiki wa APK mpya umeshindwa.');
    await outputFile.writeAsBytes(result, flush: true);
    onProgress(100);
  }

  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) { difference |= a[i] ^ b[i]; }
    return difference == 0;
  }
}
