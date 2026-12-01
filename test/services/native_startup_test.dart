import 'dart:async';
import 'dart:io';

import 'package:ex_piliplus/services/native_startup.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('native-startup-test');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  test(
    'ready waits for a real signal and uses the latest Activity token',
    () async {
      final initial = Completer<Object?>();
      final reports = <Map>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'begin') return initial.future;
        if (call.method == 'ready') reports.add(call.arguments as Map);
        return null;
      });
      final bridge = NativeStartup(channel: channel)..start();
      try {
        await Future<void>.delayed(Duration.zero);
        expect(reports, isEmpty);
        // A replacement Activity asks a cached engine for its status before the
        // original initial handshake completes.
        final response = Completer<void>();
        messenger.handlePlatformMessage(
          channel.name,
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('requestStartupStatus', {'token': 'new'}),
          ),
          (_) => response.complete(),
        );
        await response.future;
        bridge.ready('healthy');
        await Future<void>.delayed(Duration.zero);
        initial.complete({'token': 'stale'});
        await Future<void>.delayed(Duration.zero);
        expect(reports, [
          {'token': 'new', 'kind': 'healthy'},
        ]);
      } finally {
        bridge.dispose();
        messenger.setMockMethodCallHandler(channel, null);
      }
    },
  );

  test('native recovery file accepts only a small versioned request', () async {
    final dir = await Directory.systemTemp.createTemp('native-request-');
    final file = File('${dir.path}/request.json');
    try {
      expect(await readNativeRecoveryRequest(file), isNull);
      await file.writeAsString('{"version":1,"requestId":"manual"}');
      expect(await readNativeRecoveryRequest(file), 'manual');
      await file.writeAsString('{"version":2,"requestId":"manual"}');
      await expectLater(readNativeRecoveryRequest(file), throwsFormatException);
      expect(await file.exists(), isTrue);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
