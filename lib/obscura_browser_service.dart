import 'dart:convert';
import 'dart:ffi';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:path_provider/path_provider.dart';

typedef _NativeObscuraCommand = Pointer<Utf8> Function(Pointer<Utf8>);
typedef _DartObscuraCommand = Pointer<Utf8> Function(Pointer<Utf8>);
typedef _NativeObscuraFree = Void Function(Pointer<Utf8>);
typedef _DartObscuraFree = void Function(Pointer<Utf8>);

/// Dart bridge for the embedded Obscura Rust engine.
///
/// The synchronous FFI call runs in a worker isolate so navigation and DOM
/// execution never block Flutter's UI isolate. Unsupported ABIs and Android
/// versions return a normal error and let BrowserPage use WebView instead.
class ObscuraBrowserService {
  Future<Map<String, dynamic>> navigate(String url) async {
    final directory = await getApplicationSupportDirectory();
    return command({
      'op': 'navigate',
      'url': url,
      'storage_dir': '${directory.path}/obscura-browser',
    });
  }

  Future<Map<String, dynamic>> snapshot() => command({'op': 'snapshot'});

  Future<Map<String, dynamic>> action(Map<String, dynamic> action) {
    return command({
      'op': 'action',
      ...action,
    });
  }

  Future<Map<String, dynamic>> close() => command({'op': 'close'});

  Future<Map<String, dynamic>> command(Map<String, dynamic> request) {
    final encoded = jsonEncode(request);
    return Isolate.run(() => _callNative(encoded));
  }

  static Map<String, dynamic> _callNative(String request) {
    DynamicLibrary library;
    try {
      library = DynamicLibrary.open('libetuza_obscura.so');
    } catch (error) {
      return {
        'success': false,
        'engine': 'webview-fallback',
        'error': 'OBSCURA_NOT_AVAILABLE',
        'details': error.toString(),
      };
    }

    try {
      final call = library.lookupFunction<_NativeObscuraCommand, _DartObscuraCommand>(
        'etuza_obscura_command',
      );
      final free = library.lookupFunction<_NativeObscuraFree, _DartObscuraFree>(
        'etuza_obscura_free',
      );
      final input = request.toNativeUtf8(allocator: calloc);
      Pointer<Utf8> output = nullptr;
      try {
        output = call(input);
      if (output == nullptr) {
        return {
          'success': false,
          'engine': 'obscura-rust',
          'error': 'Obscura returned an empty native response.',
        };
      }
      final decoded = jsonDecode(output.toDartString());
      if (decoded is Map<String, dynamic>) return decoded;
      return {
        'success': false,
        'engine': 'obscura-rust',
        'error': 'Obscura returned an invalid response format.',
      };
    } catch (error) {
      return {
        'success': false,
        'engine': 'obscura-rust',
        'error': error.toString(),
      };
    } finally {
        if (output != nullptr) free(output);
        calloc.free(input);
      }
    } catch (error) {
      return {
        'success': false,
        'engine': 'webview-fallback',
        'error': 'OBSCURA_NATIVE_SYMBOL_UNAVAILABLE',
        'details': error.toString(),
      };
    }
  }
}
