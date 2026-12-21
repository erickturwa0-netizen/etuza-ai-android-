import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

class _DownloadItem {
  const _DownloadItem(this.name, this.url, this.size, this.savedAt);
  final String name;
  final String url;
  final int size;
  final DateTime savedAt;
}

class DownloadManagerPage extends StatefulWidget {
  const DownloadManagerPage({super.key});
  @override
  State<DownloadManagerPage> createState() => _DownloadManagerPageState();
}

class _DownloadManagerPageState extends State<DownloadManagerPage> {
  final _url = TextEditingController();
  final _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..idleTimeout = const Duration(seconds: 20);
  final List<_DownloadItem> _history = [];
  bool _busy = false;
  double? _progress;
  String? _error;
  String? _notice;

  static const int _maxBytes = 25 * 1024 * 1024;
  static const int _maxRedirects = 4;

  @override
  void dispose() {
    _url.dispose();
    _http.close(force: true);
    super.dispose();
  }

  bool _blockedIp(InternetAddress address) {
    if (address.isLoopback || address.isLinkLocal || address.isMulticast) return true;
    final b = address.rawAddress;
    if (address.type == InternetAddressType.IPv4 && b.length == 4) {
      final a = b[0], second = b[1];
      if (a == 0 || a == 10 || a == 127 || a >= 224) return true;
      if (a == 169 && second == 254) return true;
      if (a == 172 && second >= 16 && second <= 31) return true;
      if (a == 192 && second == 168) return true;
      if (a == 100 && second >= 64 && second <= 127) return true;
      if (a == 198 && (second == 18 || second == 19)) return true;
    }
    if (address.type == InternetAddressType.IPv6 && b.length == 16) {
      if ((b[0] & 0xFE) == 0xFC || (b[0] == 0xFE && (b[1] & 0xC0) == 0x80) || b.every((v) => v == 0)) return true;
    }
    return false;
  }

  Future<Uri> _validate(Uri uri) async {
    if (uri.scheme != 'https' || !uri.hasAuthority || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      throw Exception('Tumia HTTPS direct link bila username au password.');
    }
    final host = uri.host.toLowerCase();
    if (host == 'localhost' || host.endsWith('.localhost') || host.endsWith('.local') || host.endsWith('.internal')) {
      throw Exception('Private au local host imezuiwa.');
    }
    final literal = InternetAddress.tryParse(host);
    if (literal != null) {
      if (_blockedIp(literal)) throw Exception('Private/reserved IP imezuiwa.');
    } else {
      final found = await InternetAddress.lookup(host, type: InternetAddressType.any).timeout(const Duration(seconds: 8));
      if (found.isEmpty || found.any(_blockedIp)) throw Exception('Domain haijathibitishwa kuwa public.');
    }
    return uri;
  }

  String _safeName(String input) {
    var name = input.replaceAll(RegExp(r'[\r\n]'), '').replaceAll(RegExp(r'[\\/:*?"<>|]+'), '_').trim();
    name = name.replaceAll(RegExp(r'^\.+'), '');
    if (name.isEmpty) name = 'etuza-download.bin';
    if (name.length > 150) name = name.substring(name.length - 150);
    return name;
  }

  String _fileName(HttpHeaders headers, Uri uri) {
    final disposition = headers.value(HttpHeaders.contentDispositionHeader) ?? '';
    final extended = RegExp(r"filename\*=UTF-8''([^;]+)", caseSensitive: false).firstMatch(disposition);
    if (extended != null) {
      try { return _safeName(Uri.decodeComponent(extended.group(1)!)); } catch (_) {}
    }
    final normal = RegExp(r'filename="?([^";]+)"?', caseSensitive: false).firstMatch(disposition);
    if (normal != null) return _safeName(normal.group(1)!);
    if (uri.pathSegments.isNotEmpty) {
      try { return _safeName(Uri.decodeComponent(uri.pathSegments.last)); } catch (_) {}
    }
    return 'etuza-download.bin';
  }

  Future<void> _download() async {
    if (_busy) return;
    final raw = _url.text.trim();
    if (raw.isEmpty) return;
    setState(() { _busy = true; _progress = null; _error = null; _notice = null; });
    try {
      Uri? current = Uri.tryParse(raw);
      if (current == null) throw Exception('URL si sahihi.');
      HttpClientResponse? result;
      for (var hop = 0; hop <= _maxRedirects; hop++) {
        current = await _validate(current);
        final request = await _http.getUrl(current).timeout(const Duration(seconds: 15));
        request.followRedirects = false;
        request.headers.set(HttpHeaders.acceptHeader, '*/*');
        request.headers.set(HttpHeaders.userAgentHeader, 'ETUZA-AI-Android/1.0');
        final response = await request.close().timeout(const Duration(seconds: 35));
        if (response.statusCode >= 300 && response.statusCode < 400) {
          final destination = response.headers.value(HttpHeaders.locationHeader);
          await response.drain<void>();
          if (destination == null || hop == _maxRedirects) throw Exception('Redirect imezidi kikomo.');
          current = current.resolve(destination);
          continue;
        }
        result = response;
        break;
      }
      final response = result;
      final finalUri = current;
      if (response == null || finalUri == null) throw Exception('Server haikurudisha response.');
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final status = response.statusCode;
        await response.drain<void>();
        throw Exception('Server imerudisha HTTP ' + status.toString() + '.');
      }
      if (response.contentLength > _maxBytes) {
        await response.drain<void>();
        throw Exception('Faili limezidi 25 MB.');
      }
      final name = _fileName(response.headers, finalUri);
      final total = response.contentLength;
      final builder = BytesBuilder(copy: false);
      var received = 0;
      await for (final chunk in response.timeout(const Duration(seconds: 45))) {
        received += chunk.length;
        if (received > _maxBytes) throw Exception('Download imezidi kikomo cha 25 MB.');
        builder.add(chunk);
        if (total > 0 && mounted) setState(() => _progress = received / total);
      }
      final bytes = builder.takeBytes();
      if (bytes.isEmpty) throw Exception('Faili lililorudishwa ni tupu.');
      final mime = response.headers.contentType?.mimeType ?? 'application/octet-stream';
      if (mounted) setState(() { _progress = 1; _notice = 'Download imekamilika. Chagua mahali pa kuhifadhi.'; });
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Hifadhi faili iliyopakuliwa',
        fileName: name,
        bytes: Uint8List.fromList(bytes),
        mimeType: mime,
      );
      if (!mounted) return;
      if (saved == null) {
        setState(() => _notice = 'Kuhifadhi kulighairiwa.');
      } else {
        setState(() {
          _history.insert(0, _DownloadItem(name, finalUri.toString(), bytes.length, DateTime.now()));
          _notice = 'Faili limehifadhiwa: ' + name;
          _url.clear();
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() { _busy = false; _progress = null; });
    }
  }

  String _size(int value) {
    if (value >= 1024 * 1024) return (value / (1024 * 1024)).toStringAsFixed(1) + ' MB';
    if (value >= 1024) return (value / 1024).toStringAsFixed(1) + ' KB';
    return value.toString() + ' B';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('ETUZA Download Manager')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Pakua faili kutoka URL ya HTTPS', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text('Bandika direct download link. ETUZA itafuata redirect chache, itazuia private/local addresses na kukuomba uchague mahali pa kuhifadhi kwenye simu.', style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.4)),
        const SizedBox(height: 14),
        TextField(
          controller: _url,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.go,
          onSubmitted: (_) => _download(),
          decoration: const InputDecoration(labelText: 'HTTPS download URL', hintText: 'https://example.com/file.zip', prefixIcon: Icon(Icons.link), border: OutlineInputBorder()),
        ),
        const SizedBox(height: 10),
        SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: _busy ? null : _download,
          icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.download),
          label: Text(_busy ? 'Inapakua...' : 'Pakua na hifadhi'),
        )),
        if (_busy) ...[
          const SizedBox(height: 10),
          LinearProgressIndicator(value: _progress),
          Text(_progress == null ? 'Inaunganisha...' : (_progress! * 100).round().toString() + '%', style: const TextStyle(fontSize: 12, color: Colors.white70)),
        ],
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: const TextStyle(color: Colors.orangeAccent))),
        if (_notice != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_notice!, style: const TextStyle(color: Colors.lightBlueAccent))),
        const Divider(height: 30),
        const Text('Downloads za session hii', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        if (_history.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 18), child: Text('Bado hakuna faili lililohifadhiwa hapa.')),
        ..._history.map((item) => Card(child: ListTile(
          leading: const Icon(Icons.insert_drive_file_outlined),
          title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(_size(item.size) + ' • ' + item.savedAt.toLocal().toString()),
        ))),
        const SizedBox(height: 12),
        const Text('Kikomo ni 25 MB kwa download moja. Hii inatumia direct HTTPS link uliyoweka; haichukui login details za tovuti.', style: TextStyle(color: Colors.white60, fontSize: 11, height: 1.4)),
      ],
    ),
  );
}
