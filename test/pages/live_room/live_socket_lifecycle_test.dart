import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:yuri/tcp/live.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  LiveMessageStream room(HttpServer server, List<String> paths) =>
      LiveMessageStream(
        streamToken: 'local-fixture',
        roomId: 1,
        uid: 0,
        servers: [
          for (final path in paths) 'ws://127.0.0.1:${server.port}/$path',
        ],
      );

  test('closing during handshake cancels fallback servers', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final pending = Completer<HttpRequest>();
    final paths = <String>[];
    server.listen((request) async {
      paths.add(request.uri.path);
      if (paths.length == 1) {
        pending.complete(request);
      } else {
        final socket = await WebSocketTransformer.upgrade(request);
        await socket.close();
      }
    });
    final client = room(server, ['pending', 'fallback']);
    final opening = client.init();
    final request = await pending.future;
    client.close();
    request.response.statusCode = HttpStatus.serviceUnavailable;
    await request.response.close();
    await opening;
    await client.init();
    expect(paths, ['/pending']);
  });

  test(
    'repeated room switches release actual loopback sockets and listeners',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final closed = StreamController<int>();
      addTearDown(closed.close);
      var active = 0;
      var opened = 0;
      var callbacks = 0;
      final ack = AuthPackage(
        header: const PackageHeader(protocolVer: 1, operationCode: 8, seq: 1),
        body: _Ack(),
      ).marshal();
      server.listen((request) async {
        final ws = await WebSocketTransformer.upgrade(request);
        active++;
        opened++;
        ws.listen((frame) {
          final header = PackageHeaderRes.fromBytesData(frame as Uint8List);
          if (header?.operationCode == 7) ws.add(ack);
        }, onDone: () => closed.add(--active));
      });
      final events = StreamIterator(closed.stream);
      addTearDown(events.cancel);
      for (var i = 0; i < 50; i++) {
        final client = room(server, ['room']);
        final authenticated = Completer<void>();
        client.addEventListener((_) {
          callbacks++;
          authenticated.complete();
        });
        await Future.wait([client.init(), client.init()]);
        await authenticated.future;
        expect(active, 1);
        client
          ..close()
          ..close();
        expect(await events.moveNext(), isTrue);
        expect(events.current, 0);
        expect(callbacks, i + 1);
      }
      expect(opened, 50);
    },
  );
}

class _Ack implements Message {
  @override
  String toJsonStr() => jsonEncode({'code': 0});
}
