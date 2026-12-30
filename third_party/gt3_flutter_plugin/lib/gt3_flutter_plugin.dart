// iOS-only Flutter bridge for the GeeTest 0.1.1 native plugin.
import 'dart:async';

import 'package:flutter/services.dart';

/// The native SDK exposes one modal and one event channel per process.
abstract final class Gt3FlutterPlugin {
  static const _channel = MethodChannel('gt3_flutter_plugin');
  static bool _active = false;

  static Future<Map<String, dynamic>?> verify(
    String gt,
    String challenge, {
    void Function()? onClose,
    void Function()? onError,
  }) async {
    if (_active) return null;
    _active = true;
    final completion = Completer<Map<String, dynamic>?>();
    _channel.setMethodCallHandler((call) async {
      if (completion.isCompleted) return;
      switch (call.method) {
        case 'onClose':
          completion.complete(null);
          onClose?.call();
        case 'onError':
          completion.complete(null);
          onError?.call();
        case 'onResult':
          final message = call.arguments;
          if (message is Map &&
              message['code'] == '1' &&
              message['result'] is Map) {
            completion
                .complete(Map<String, dynamic>.from(message['result'] as Map));
          } else {
            completion.complete(null);
          }
      }
    });
    try {
      await _channel.invokeMethod<void>('initWithConfig', {
        'timeout': 8.0,
        'serviceNode': 0,
        'bgInteraction': true,
      });
      if (!completion.isCompleted) {
        await _channel.invokeMethod<void>('startCaptcha', {
          'gt': gt,
          'challenge': challenge,
          'success': true,
        });
      }
      return await completion.future;
    } on PlatformException {
      onError?.call();
      return null;
    } on MissingPluginException {
      onError?.call();
      return null;
    } finally {
      _channel.setMethodCallHandler(null);
      _active = false;
    }
  }
}
