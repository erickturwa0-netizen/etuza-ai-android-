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
  WebSocket? _whatsAppSocket;
  StreamSubscription<dynamic>? _whatsAppSubscription;
  Completer<void>? _whatsAppConnected;
  final Map<String, Completer<Map<String, dynamic>>> _pendingActions = {};
  Timer? _plannedReconnect;
  bool _wantsWhatsApp = false;
  bool _connecting = false;
  bool _connected = false;
  bool _closingSocket = false;
  String? _accessToken;

  void Function(String qr)? onWhatsAppQr;
  void Function(Map<String, dynamic> event)? onWhatsAppMessage;
  void Function(String status, String? message)? onWhatsAppStatus;

  Future<Map<String, dynamic>> plan({
    required String token,
    required String prompt,
    required String model,
    String platform = 'auto',
    String conversationContext = '',
  }) async {
    final req = await _http.postUrl(Uri.parse(aiEndpoint));
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    req.headers.contentType = ContentType.json;
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    req.add(utf8.encode(jsonEncode({
      'agentAction': 'messaging_plan',
      'prompt': prompt,
      'conversationContext': conversationContext,
      'model': model,
      'platform': platform,
    })));
    final response = await req.close().timeout(const Duration(seconds: 65));
    final decoded = _decodeResponse(
      await response.transform(utf8.decoder).join(),
    );
    if (response.statusCode < 200 || response.statusCode >= 300 ||
        decoded['success'] != true) {
      throw Exception(decoded['error']?.toString() ??
          'ETUZA messaging planner imeshindwa.');
    }
    return decoded;
  }

  Future<Map<String, dynamic>> executeTelegram({
    required String token,
    required Map<String, dynamic> action,
    required bool confirmed,
  }) async {
    final args = action['arguments'] is Map
        ? Map<String, dynamic>.from(action['arguments'] as Map)
        : <String, dynamic>{};
    final imageBase64 = args.remove('imageBase64');
    final imageMimeType = args.remove('mimeType');
    final body = <String, dynamic>{
      'action': 'accountCommand',
      'command': action['operation'],
      'arguments': args,
      'confirmed': confirmed,
    };
    if (imageBase64 is String && imageMimeType is String) {
      body['imageData'] = imageBase64;
      body['imageMimeType'] = imageMimeType;
    }
    final req = await _http.postUrl(Uri.parse(telegramEndpoint));
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    req.headers.contentType = ContentType.json;
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    req.add(utf8.encode(jsonEncode(body)));
    final response = await req.close().timeout(const Duration(seconds: 100));
    final decoded = _decodeResponse(
      await response.transform(utf8.decoder).join(),
    );
    if (response.statusCode < 200 || response.statusCode >= 300 ||
        decoded['ok'] != true) {
      throw Exception(decoded['error']?.toString() ??
          decoded['code']?.toString() ??
          'Telegram action imeshindwa.');
    }
    return decoded;
  }

  Future<void> ensureWhatsAppConnected(String token) async {
    _accessToken = token;
    if (_connected &&
        _whatsAppSocket?.readyState == WebSocket.open) return;
    if (_connecting && _whatsAppConnected != null) {
      return _whatsAppConnected!.future.timeout(
        const Duration(seconds: 160),
      );
    }
    _wantsWhatsApp = true;
    _connecting = true;
    _connected = false;
    _whatsAppConnected = Completer<void>();
    onWhatsAppStatus?.call('connecting', 'Inaanzisha WhatsApp Linked Device session.');
    try {
      final socket = await WebSocket.connect(
        whatsappSocketUrl,
        headers: {HttpHeaders.authorizationHeader: token},
      ).timeout(const Duration(seconds: 30));
      _whatsAppSocket = socket;
      _whatsAppSubscription = socket.listen(
        _handleWhatsAppEvent,
        onError: (Object error) {
          _connected = false;
          _completeConnectionError(error);
        },
        onDone: () {
          _connected = false;
          _whatsAppSocket = null;
          _whatsAppSubscription = null;
          if (_closingSocket) return;
          onWhatsAppStatus?.call('disconnected', 'WhatsApp WebSocket imefungwa.');
          _failPendingActions('WhatsApp session imefungwa.');
          if (_wantsWhatsApp) _scheduleReconnect(const Duration(seconds: 3));
        },
        cancelOnError: false,
      );
      await _whatsAppConnected!.future.timeout(
        const Duration(seconds: 160),
        onTimeout: () => throw Exception(
          'WhatsApp bado haijaunganishwa. Scan QR inayoonekana kwenye chat au fungua Connectors uunganishe tena.',
        ),
      );
    } catch (e) {
      _connecting = false;
      _connected = false;
      _wantsWhatsApp = false;
      _completeConnectionError(e);
      rethrow;
    } finally {
      _connecting = false;
    }
  }

  void _handleWhatsAppEvent(dynamic raw) {
    try {
      final decoded = jsonDecode(raw.toString());
      if (decoded is! Map) return;
      final event = Map<String, dynamic>.from(decoded);
      final type = event['type']?.toString() ?? '';
      if (type == 'qr') {
        final qr = event['qr']?.toString() ?? '';
        if (qr.isNotEmpty) onWhatsAppQr?.call(qr);
        onWhatsAppStatus?.call('pairing', 'Fungua WhatsApp > Linked Devices na scan QR.');
        return;
      }
      if (type == 'heartbeat' || type == 'pong') return;
      if (type == 'status') {
        final status = event['status']?.toString() ?? 'unknown';
        onWhatsAppStatus?.call(status, event['message']?.toString());
        if (status == 'connected') {
          _connected = true;
          if (!(_whatsAppConnected?.isCompleted ?? true)) {
            _whatsAppConnected!.complete();
          }
          onWhatsAppQr?.call('');
          final seconds = event['reconnectAfterSeconds'];
          if (seconds is num && seconds > 0) {
            _scheduleReconnect(Duration(seconds: seconds.toInt()));
          }
        } else if (status == 'logged_out') {
          _connected = false;
          _wantsWhatsApp = false;
          _failPendingActions('WhatsApp Linked Device imeondolewa; scan QR mpya.');
        }
        return;
      }
      if (type == 'message.event') {
        onWhatsAppMessage?.call(event);
        return;
      }
      if (type == 'account.action.result') {
        final id = event['requestId']?.toString() ?? '';
        final completer = _pendingActions.remove(id);
        if (completer != null && !completer.isCompleted) {
          completer.complete(event);
        }
        return;
      }
      if (type == 'error') {
        final message = event['message']?.toString() ??
            'WhatsApp server imekataa ombi.';
        final code = event['code']?.toString() ?? '';
        if (code == 'SESSION_ALREADY_ACTIVE') {
          _wantsWhatsApp = false;
          _connected = false;
        }
        _completeConnectionError(Exception(message));
        _failPendingActions(message);
        onWhatsAppStatus?.call('error', message);
      }
    } catch (_) {
      onWhatsAppStatus?.call('error', 'WhatsApp server response haikusomeka.');
    }
  }

  void _completeConnectionError(Object error) {
    final completer = _whatsAppConnected;
    if (completer != null && !completer.isCompleted && !_connected) {
      completer.completeError(error);
    }
  }

  void _failPendingActions(String message) {
    for (final entry in _pendingActions.entries.toList()) {
      if (!entry.value.isCompleted) {
        entry.value.completeError(Exception(message));
      }
    }
    _pendingActions.clear();
  }

  void _scheduleReconnect(Duration delay) {
    _plannedReconnect?.cancel();
    _plannedReconnect = Timer(delay, () async {
      if (!_wantsWhatsApp) return;
      await _closeWhatsAppSocket(sendDisconnect: false);
      if (!_wantsWhatsApp) return;
      try {
        await ensureWhatsAppConnected(_accessToken ?? '');
      } catch (e) {
        onWhatsAppStatus?.call('error', e.toString());
      }
    });
  }

  void _scheduleReconnectAfterClose() {
    _plannedReconnect?.cancel();
    _plannedReconnect = Timer(const Duration(seconds: 3), () async {
      if (!_wantsWhatsApp) return;
      try {
        await ensureWhatsAppConnected(_accessToken ?? '');
      } catch (e) {
        onWhatsAppStatus?.call('error', e.toString());
      }
    });
  }

  Future<Map<String, dynamic>> executeWhatsApp({
    required String token,
    required Map<String, dynamic> action,
    required bool confirmed,
  }) async {
    await ensureWhatsAppConnected(token);
    final socket = _whatsAppSocket;
    if (socket == null || socket.readyState != WebSocket.open) {
      throw Exception('WhatsApp session haipo.');
    }
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final completer = Completer<Map<String, dynamic>>();
    _pendingActions[id] = completer;
    final args = action['arguments'] is Map
        ? Map<String, dynamic>.from(action['arguments'] as Map)
        : <String, dynamic>{};
    final imageBase64 = args.remove('imageBase64');
    final imageMimeType = args.remove('mimeType');
    socket.add(jsonEncode({
      'type': 'account.action',
      'requestId': id,
      'action': action['operation'],
      ...args,
      'confirmed': confirmed,
      if (imageBase64 is String && imageMimeType is String) ...{
        'imageData': imageBase64,
        'imageMimeType': imageMimeType,
      },
    }));
    final result = await completer.future.timeout(
      const Duration(seconds: 95),
      onTimeout: () {
        _pendingActions.remove(id);
        throw Exception('WhatsApp action haikujibu kwa wakati.');
      },
    );
    if (result['ok'] != true) {
      throw Exception(result['error']?.toString() ??
          result['code']?.toString() ??
          'WhatsApp action imeshindwa.');
    }
    return result;
  }

  Future<void> _closeWhatsAppSocket({bool sendDisconnect = true}) async {
    _plannedReconnect?.cancel();
    _plannedReconnect = null;
    final socket = _whatsAppSocket;
    final subscription = _whatsAppSubscription;
    _whatsAppSocket = null;
    _whatsAppSubscription = null;
    _connected = false;
    if (socket != null) {
      _closingSocket = true;
      try {
        if (sendDisconnect && socket.readyState == WebSocket.open) {
          socket.add(jsonEncode({'type': 'disconnect'}));
          await Future<void>.delayed(const Duration(milliseconds: 150));
        }
        await subscription?.cancel();
        await socket.close(WebSocketStatus.normalClosure, 'ETUZA AI session closed');
      } catch (_) {
        await subscription?.cancel();
      } finally {
        _closingSocket = false;
      }
    }
  }

  Future<void> disconnectWhatsApp() async {
    _wantsWhatsApp = false;
    _failPendingActions('WhatsApp session imesitishwa.');
    await _closeWhatsAppSocket();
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

  Future<void> dispose() async {
    await disconnectWhatsApp();
    _http.close(force: true);
  }
}
