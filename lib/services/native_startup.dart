import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ex_piliplus/services/logger.dart';
import 'package:flutter/services.dart';

/// A new Activity must explicitly ask the running Dart engine for its status.
/// A late reply for a previous Activity cannot dismiss the native timeout UI.
class NativeStartup {
  NativeStartup({
    this.channel = const MethodChannel(
      'io.github.sanshanhyo.expiliplus/startup_recovery',
    ),
  });

  final MethodChannel channel;
  String? _token;
  String? _readyKind;
  int _requests = 0;

  void start() {
    channel.setMethodCallHandler((call) async {
      if (call.method == 'requestStartupStatus') {
        _requests++;
        _acceptToken(call.arguments);
        await _report();
      }
    });
    final generation = _requests;
    unawaited(() async {
      try {
        final result = await channel.invokeMethod<Object?>('begin');
        if (generation != _requests) return;
        _acceptToken(result);
        await _report();
      } catch (error, stack) {
        LoggerUtils.reportWarning(
          'Native startup handshake unavailable',
          error: error,
          stackTrace: stack,
        );
      }
    }());
  }

  void _acceptToken(Object? arguments) {
    if (arguments is Map &&
        arguments['token'] is String &&
        (arguments['token'] as String).isNotEmpty) {
      _token = arguments['token'] as String;
    }
  }

  void ready(String kind) {
    _readyKind = kind;
    unawaited(_report());
  }

  Future<void> _report() async {
    final token = _token;
    final kind = _readyKind;
    if (token == null || kind == null) return;
    try {
      await channel.invokeMethod<void>('ready', {'token': token, 'kind': kind});
    } catch (error, stack) {
      LoggerUtils.reportWarning(
        'Native startup status unavailable',
        error: error,
        stackTrace: stack,
      );
    }
  }

  void dispose() => channel.setMethodCallHandler(null);
}

/// The recovery process writes this request after retiring the failed process.
/// Keep it until begin() has durably recorded its ID in the startup journal.
Future<String?> readNativeRecoveryRequest(File file) async {
  if (!await file.exists()) return null;
  if (await file.length() > 4096) {
    throw const FormatException('Native recovery request is too large');
  }
  final data = jsonDecode(await file.readAsString());
  if (data is! Map ||
      data['version'] != 1 ||
      data['requestId'] is! String ||
      (data['requestId'] as String).isEmpty ||
      (data['requestId'] as String).length > 128) {
    throw const FormatException('Invalid native recovery request');
  }
  return data['requestId'] as String;
}
