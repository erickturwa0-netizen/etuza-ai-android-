import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _visionAgentEndpoint =
    'https://etuza-tunnel-plus-web-etuzakis-projects.vercel.app/api/ai-chat';

class ImageRecognitionPage extends StatefulWidget {
  const ImageRecognitionPage({super.key});

  @override
  State<ImageRecognitionPage> createState() => _ImageRecognitionPageState();
}

class _ImageRecognitionPageState extends State<ImageRecognitionPage> {
  final _question = TextEditingController();
  final _http = HttpClient();
  final _labeler = ImageLabeler(
    options: ImageLabelerOptions(confidenceThreshold: 0.35),
  );
  final _textRecognizer = TextRecognizer(
    script: TextRecognitionScript.latin,
  );

  String? _imagePath;
  String? _imageName;
  String? _error;
  String? _aiReply;
  String _recognizedText = '';
  List<ImageLabel> _labels = [];
  bool _recognizing = false;
  bool _askingAi = false;
  bool _sendOriginalToCloud = false;

  @override
  void dispose() {
    _question.dispose();
    _http.close(force: true);
    _labeler.close();
    _textRecognizer.close();
    super.dispose();
  }

  Future<void> _pickAndRecognize() async {
    if (_recognizing) return;
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
        withData: false,
      );
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.single;
      final path = file.path;
      if (path == null || path.isEmpty) {
        throw Exception('Picha haikupatikana kama faili linalosomeka kwenye kifaa.');
      }
      final imageFile = File(path);
      final size = await imageFile.length();
      if (size <= 0 || size > 20 * 1024 * 1024) {
        throw Exception('Chagua picha yenye ukubwa wa 1 byte hadi 20 MB.');
      }

      setState(() {
        _imagePath = path;
        _imageName = file.name;
        _labels = [];
        _recognizedText = '';
        _aiReply = null;
        _error = null;
        _recognizing = true;
      });

      final input = InputImage.fromFilePath(path);
      final results = await Future.wait([
        _labeler.processImage(input),
        _textRecognizer.processImage(input),
      ]);
      final labels = (results[0] as List<ImageLabel>)
        ..sort((a, b) => b.confidence.compareTo(a.confidence));
      final text = results[1] as RecognizedText;

      if (!mounted) return;
      setState(() {
        _labels = labels.take(20).toList();
        _recognizedText = text.text;
        _recognizing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _recognizing = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _askAi() async {
    if (_askingAi || _imagePath == null ||
        (!_sendOriginalToCloud && _labels.isEmpty && _recognizedText.trim().isEmpty)) {
      return;
    }
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) {
      setState(() => _error = 'Ingia kwenye ETUZA AI admin session kwanza.');
      return;
    }

    final labelText = _labels
        .map((item) =>
            '${item.label} (${(item.confidence * 100).toStringAsFixed(0)}%)')
        .join(', ');
    final question = _question.text.trim().isEmpty
        ? 'Eleza picha hii, ainisha vitu vinavyoonekana na fafanua maandishi yaliyotambuliwa.'
        : _question.text.trim();
    final prompt = [
      'You are ETUZA AI Vision Analyst.',
      'Image file: ${_imageName ?? 'selected image'}',
      'On-device image labels and confidence: ${labelText.isEmpty ? 'No labels detected' : labelText}',
      'On-device OCR text:',
      _recognizedText.isEmpty ? 'No readable text detected.' : _recognizedText,
      'User question: $question',
      'Explain uncertainty and distinguish observed evidence from inference.',
    ].join('\n');

    setState(() {
      _askingAi = true;
      _error = null;
      _aiReply = null;
    });
    try {
      final request = await _http.postUrl(Uri.parse(_visionAgentEndpoint));
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer ${session.accessToken}',
      );
      request.headers.contentType = ContentType.json;
      final payload = <String, dynamic>{};
      if (_sendOriginalToCloud) {
        final imageFile = File(_imagePath!);
        final bytes = await imageFile.readAsBytes();
        if (bytes.length > 2 * 1024 * 1024) {
          throw Exception('Picha ya cloud vision lazima iwe chini ya 2 MB. Picha ya awali bado imechambuliwa kwenye simu.');
        }
        final extension = (_imageName ?? '').toLowerCase().split('.').last;
        final mimeType = switch (extension) {
          'jpg' || 'jpeg' => 'image/jpeg',
          'png' => 'image/png',
          'webp' => 'image/webp',
          _ => throw Exception('Cloud vision inakubali JPG, PNG au WEBP pekee.'),
        };
        payload.addAll({
          'text': prompt,
          'attachments': [{
            'name': _imageName ?? 'image',
            'mimeType': mimeType,
            'data': base64Encode(bytes),
          }],
        });
      } else {
        payload.addAll({
          'agentAction': 'orchestrate',
          'prompt': prompt,
        });
      }
      request.add(utf8.encode(jsonEncode(payload)));
      final response = await request.close().timeout(
        const Duration(seconds: 190),
      );
      final raw = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(raw);
      if (decoded is! Map ||
          response.statusCode < 200 ||
          response.statusCode >= 300) {
        throw Exception(decoded is Map
            ? (decoded['error']?.toString() ?? 'Vision AI request failed.')
            : 'Server response si sahihi.');
      }
      if (!mounted) return;
      setState(() {
        _aiReply = decoded['reply']?.toString() ?? 'Hakuna jibu la AI.';
        _askingAi = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _askingAi = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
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
                  Icon(Icons.document_scanner_outlined, size: 25),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ETUZA Image Recognition',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                ]),
                const SizedBox(height: 6),
                const Text(
                  'Chagua picha au screenshot. ML Kit hutambua vitu na kusoma maandishi kwenye simu. Kutuma picha asili kwa Cloud Vision ni hiari na kunahitaji kuchaguliwa.',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _recognizing ? null : _pickAndRecognize,
                    icon: _recognizing
                        ? const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.add_photo_alternate_outlined),
                    label: Text(_recognizing ? 'Inachambua picha...' : 'Chagua picha'),
                  ),
                ),
                if (_imagePath != null) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 300),
                      child: Image.file(
                        File(_imagePath!),
                        width: double.infinity,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    _imageName ?? '',
                    style: const TextStyle(color: Colors.white60, fontSize: 11),
                  ),
                ],
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: SelectableText(
                      _error!,
                      style: const TextStyle(color: Colors.orangeAccent),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (_imagePath != null && !_recognizing) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Vitu vilivyotambuliwa',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  if (_labels.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text('Hakuna label iliyopatikana.'),
                    ),
                  ..._labels.map((item) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(children: [
                          Expanded(child: Text(item.label)),
                          Text(
                            '${(item.confidence * 100).toStringAsFixed(0)}%',
                            style: const TextStyle(color: Colors.greenAccent),
                          ),
                        ]),
                      )),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Maandishi yaliyosomwa (OCR)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    _recognizedText.isEmpty
                        ? 'Hakuna maandishi yanayosomeka yaliyopatikana.'
                        : _recognizedText,
                  ),
                  if (_recognizedText.isNotEmpty)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Maandishi yanaweza kuchaguliwa na kunakiliwa hapo juu.')),
                        ),
                        icon: const Icon(Icons.copy),
                        label: const Text('Chagua / nakili'),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Uliza ETUZA AI kuhusu picha',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _question,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      hintText: 'Mfano: Eleza error kwenye screenshot hii...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _sendOriginalToCloud,
                    onChanged: _askingAi
                        ? null
                        : (value) => setState(() => _sendOriginalToCloud = value == true),
                    title: const Text('Tuma picha ya asili kwa Cloud Vision AI', style: TextStyle(fontSize: 12)),
                    subtitle: const Text(
                      'Hiari. Picha itatumwa kwa ETUZA server/NVIDIA kwa uchambuzi wa kuona. Inahitaji NVIDIA_API_KEY kwenye Vercel; bila kuchagua, AI itatumia labels na OCR za simu.',
                      style: TextStyle(fontSize: 10, color: Colors.white70),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _askingAi ? null : _askAi,
                      icon: _askingAi
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_awesome),
                      label: Text(_askingAi ? 'AI inachambua...' : 'Uliza AI'),
                    ),
                  ),
                  if (_aiReply != null) ...[
                    const Divider(height: 22),
                    SelectableText(_aiReply!),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
