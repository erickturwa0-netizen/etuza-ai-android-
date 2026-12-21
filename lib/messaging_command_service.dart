import 'dart:async';
import 'dart:convert';
import 'dart:io';

class MessagingCommandService {
  static const String aiEndpoint =
      'https://etuza-tunnel-plus-web-etuzakis-projects.vercel.app/api/ai-chat';
  static const String telegramEndpoint =
      'https://etuza-tunnel-plus-web-etuzakis-projects.vercel.app/api/telegram-auth';
  static const String whatsappSocketUrl =
      'wss://etuza-tunnel-plus-web-etuzakis-projects.vercel.app/api/telegram-auth?mode=whatsapp';

  final HttpClient _http = HttpClient();

  Future<Map<String, dynamic>> plan({
    required String token,
    required String request,
    required String model,
    String platform = 'auto',
  }) async {
    final uri = Uri.parse(aiEndpoint);
    final req = await _http.postUrl(uri);
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    req.headers.contentType = ContentType.json;
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    req.add(utf8.encode(jsonEncode({
      'agentAction': 'messaging_plan',
      'request': request,
      'model': model,
      'platform': platform,
    })));
    final response = await req.close().timeout(const Duration(seconds: 65));
    final raw = await response.transform(utf8.decoder).join();
    final decoded = _decodeResponse(raw);
    if (response.statusCode < 200 || response.statusCode >= 300 ||
        decoded['success'] != true) {
      throw Exception(decoded['error']?.toString() ??
          'ETUZA messaging planner imeshindwa.');
    }
    return decoded;
  }

  Future<Map<String, dynamic>> executeTelegram({
    required String token,
    required Map<String, dynamic> plan,
    required bool confirmed,
    List<int>? imageBytes,
    String? imageMimeType,
  }) async {
    final uri = Uri.parse(telegramEndpoint);
    final req = await _http.postUrl(uri);
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    req.headers.contentType = ContentType.json;
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final body = <String, dynamic>{
      'action': 'accountCommand',
      'command': plan['action'],
      'arguments': plan['arguments'] is Map
          ? Map<String, dynamic>.from(plan['arguments'] as Map)
          : <String, dynamic>{},
      'confirmed': confirmed,
    };
    if (imageBytes != null && imageMimeType != null) {
      body['imageData'] = base64Encode(imageBytes);
      body['imageMimeType'] = imageMimeType;
    }
    req.add(utf8.encode(jsonEncode(body)));
    final response = await req.close().timeout(const Duration(seconds: 100));
    final raw = await response.transform(utf8.decoder).join();
    final decoded = _decodeResponse(raw);
    if (response.statusCode < 200 || response.statusCode >= 300 ||
        decoded['ok'] != true) {
      throw Exception(decoded['error']?.toString() ??
          decoded['code']?.toString() ??
          'Telegram action imeshindwa.');
    }
    return decoded;
  }

  Future<Map<String, dynamic>> executeWhatsApp({
    required String token,
    required Map<String, dynamic> plan,
    required bool confirmed,
    List<int>? imageBytes,
    String? imageMimeType,
    void Function(String qr)? onQr,
    void Function(Map<String, dynamic> event)? onIncomingMessage,
  }) async {
    WebSocket? socket;
    StreamSubscription<dynamic>? subscription;
    final connected = Completer<void>();
    final completed = Completer<Map<String, dynamic>>();
    String? requestId;

    void send(Map<String, dynamic> value) {
      final current = socket;
      if (current == null || current.readyState != WebSocket.open) {
        throw Exception('WhatsApp WebSocket haipo. Unganisha tena.');
      }
      current.add(jsonEncode(value));
    }

    try {
      socket = await WebSocket.connect(
        whatsappSocketUrl,
        headers: {HttpHeaders.authorizationHeader: 'Bearer $token'},
      ).timeout(const Duration(seconds: 30));

      subscription = socket.listen(
        (raw) {
          try {
            final decoded = jsonDecode(raw.toString());
            if (decoded is! Map) return;
            final event = Map<String, dynamic>.from(decoded);
            final type = event['type']?.toString() ?? '';
            if (type == 'qr') {
              final qr = event['qr']?.toString() ?? '';
              if (qr.isNotEmpty) onQr?.call(qr);
              return;
            }
            if (type == 'status' && event['status'] == 'connected') {
              if (!connected.isCompleted) connected.complete();
              return;
            }
            if (type == 'message.event') {
              onIncomingMessage?.call(event);
              return;
            }
            if (type == 'account.action.result' &&
                event['requestId']?.toString() == requestId) {
              if (!completed.isCompleted) completed.complete(event);
              return;
            }
            if (type == 'error') {
              final message = event['message']?.toString() ??
                  'WhatsApp server imekataa ombi.';
              if (!connected.isCompleted) {
                connected.completeError(Exception(message));
              } else if (!completed.isCompleted) {
                completed.completeError(Exception(message));
              }
            }
          } catch (_) {
            if (!connected.isCompleted) {
              connected.completeError(
                Exception('WhatsApp server imerudisha response isiyosomeka.'),
              );
            }
          }
        },
        onError: (Object error) {
          if (!connected.isCompleted) connected.completeError(error);
          if (!completed.isCompleted) completed.completeError(error);
        },
        onDone: () {
          if (!connected.isCompleted) {
            connected.completeError(
              Exception('WhatsApp WebSocket imefungwa kabla ya kuunganishwa.'),
            );
          }
          if (!completed.isCompleted) {
            completed.completeError(
              Exception('WhatsApp WebSocket imefungwa kabla ya action kuisha.'),
            );
          }
        },
        cancelOnError: false,
      );

      await connected.future.timeout(
        const Duration(seconds: 150),
        onTimeout: () => throw Exception(
          'WhatsApp bado haijaunganishwa. Scan QR inayoonekana kwenye chat au jaribu tena.',
        ),
      );

      requestId = DateTime.now().microsecondsSinceEpoch.toString();
      final args = plan['arguments'] is Map
          ? Map<String, dynamic>.from(plan['arguments'] as Map)
          : <String, dynamic>{};
      send({
        'type': 'account.action',
        'requestId': requestId,
        'action': plan['action'],
        ...args,
        'confirmed': confirmed,
        if (imageBytes != null && imageMimeType != null) ...{
          'imageData': base64Encode(imageBytes),
          'imageMimeType': imageMimeType,
        },
      });

      final result = await completed.future.timeout(
        const Duration(seconds: 90),
        onTimeout: () => throw Exception('WhatsApp action haikujibu kwa wakati.'),
      );
      if (result['ok'] != true) {
        throw Exception(result['error']?.toString() ??
            result['code']?.toString() ??
            'WhatsApp action imeshindwa.');
      }
      return result;
    } finally {
      try {
        if (socket != null && socket.readyState == WebSocket.open) {
          socket.add(jsonEncode({'type': 'disconnect'}));
          await Future<void>.delayed(const Duration(milliseconds: 150));
          await socket.close(WebSocketStatus.normalClosure, 'AI action complete');
        }
      } catch (_) {}
      await subscription?.cancel();
    }
  }

  Map<String, dynamic> _decodeResponse(String raw) {
    dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      throw Exception('ETUZA server imerudisha majibu yasiyosomeka.');
    }
    if (decoded is! Map) {
      throw Exception('ETUZA server response si sahihi.');
    }
    return Map<String, dynamic>.from(decoded);
  }

  void dispose() {
    _http.close(force: true);
  }
}
