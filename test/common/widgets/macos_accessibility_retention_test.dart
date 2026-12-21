import 'dart:async';
import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:io';
import 'dart:isolate';

import 'package:ex_piliplus/common/widgets/macos_accessibility_messenger.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Simulate the native side keeping a response callback alive forever.
class _NoReply extends Fake implements BinaryMessenger {
  final pending = <Completer<ByteData?>>[];
  @override
  Future<ByteData?> send(String channel, ByteData? message) {
    final response = Completer<ByteData?>();
    pending.add(response);
    return response.future;
  }
}

class _Page {
  void report(Object error) => throw StateError('$this: $error');
}

@pragma('vm:never-inline')
WeakReference<_Page> _send(BinaryMessenger messenger, int id) {
  final node = _Page();
  const channel = SystemChannels.accessibility;
  final payload = channel.codec.encodeMessage({
    'type': ['tap', 'longPress', 'focus', 'tooltip', 'announce'][id % 5],
    'data': <String, Object?>{},
    'nodeId': id,
  });
  // Same capture pattern as SemanticsNode.sendEvent.
  unawaited(
    messenger
        .send(channel.name, payload)!
        .then<void>(
          (_) {},
          onError: (Object error, StackTrace _) => node.report(error),
        ),
  );
  return WeakReference(node);
}

Future<void> _collect(Uri uri) async {
  final socket = await WebSocket.connect(
    uri.replace(scheme: 'ws', path: '${uri.path}ws').toString(),
  );
  try {
    socket.add(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'getAllocationProfile',
        'params': {
          'isolateId': dev.Service.getIsolateId(Isolate.current),
          'gc': true,
        },
      }),
    );
    final response = jsonDecode(await socket.first as String) as Map;
    expect(response['error'], isNull);
  } finally {
    await socket.close();
  }
}

void main() {
  test(
    'macOS one-way notifications release captured objects after GC',
    () async {
      final uri = (await dev.Service.getInfo()).serverUri;
      if (uri == null) {
        markTestSkipped('requires flutter test --enable-vmservice');
        return;
      }
      final native = _NoReply();
      var delivered = 0;
      final fixed = MacOSAccessibilityMessenger(native, (
        name,
        bytes,
        callback,
      ) {
        expect(callback, isNull);
        delivered++;
      });
      const n = 1000;
      final old = List.generate(n, (i) => _send(native, i));
      final current = List.generate(n, (i) => _send(fixed, i));
      await Future<void>.delayed(Duration.zero);
      await _collect(uri);
      expect(delivered, n);
      expect(native.pending.length, n);
      expect(old.where((ref) => ref.target != null).length, n);
      expect(current.where((ref) => ref.target != null), isEmpty);
      for (final response in native.pending) {
        response.complete();
      }
      await Future<void>.delayed(Duration.zero);
      await _collect(uri);
      expect(old.where((ref) => ref.target != null), isEmpty);
    },
  );
}
