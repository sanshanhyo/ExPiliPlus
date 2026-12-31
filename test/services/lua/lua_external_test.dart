import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' show Get, GetNavigation;
import 'package:material_ui/material_ui.dart';
import 'package:yuri/services/lua/lua_contract.dart';
import 'package:yuri/services/lua/lua_external.dart';
import 'package:yuri/services/lua/lua_invocation.dart';
import 'package:yuri/services/lua/lua_service.dart';

void main() {
  test('personal content conflicts with public access', () {
    Map<String, Object?> manifest(List<String> p) => {
      'api': 1,
      'id': 'a',
      'name': 'a',
      'permissions': p,
      'hooks': ['page', 'action', 'result'],
      'methods': ['service.readJson'],
    };
    expect(validateLuaManifest(manifest(['service.read'])).methods, [
      'service.readJson',
    ]);
    for (final p in [
      <String>[],
      ['service.read', 'favorites.read'],
      ['service.read', 'file.choose'],
      ['service.read', 'media.pick'],
    ]) {
      expect(() => validateLuaManifest(manifest(p)), throwsFormatException);
    }
    expect(
      () => validateLuaRequests(
        [
          {
            'id': 'q',
            'method': 'service.readJson',
            'args': {'url': 'x'},
          },
        ],
        methods: ['service.readJson'],
      ),
      throwsFormatException,
    );
  });
  test('public HTTPS resource constraints', () {
    expect(
      parseLuaPublicResource('https://assets.example.org:443/list.json')?.path,
      '/list.json',
    );
    for (final uri in [
      'http://example.org',
      'https://example.org:80',
      'https://example.org/data?q=1',
      'https://example.org/#tag',
      'https://site.local/data',
      'https://localhost/',
      'https://user@example.org/',
      'https://127.0.0.1/',
      'https://example.org/a/../b',
    ]) {
      expect(parseLuaPublicResource(uri), isNull);
    }
    for (final host in [
      '127.0.0.1',
      '192.168.10.2',
      '10.1.0.1',
      '169.254.0.1',
      '::1',
      'fe80::3',
      '::ffff:192.168.1.1',
      '2001:db8::1',
    ]) {
      expect(luaPublicAddress(InternetAddress(host)), isFalse);
    }
    expect(luaPublicAddress(InternetAddress('1.1.1.1')), isTrue);
    expect(luaPublicAddress(InternetAddress('2606:4700:4700::1111')), isTrue);
  });
  test('bounded structured data', () {
    validateExternalTree({
      'ok': [true, null, 1],
    });
    for (final v in [
      'x',
      {'k': 'x' * 4097},
      [double.nan],
      List.filled(2049, 0),
    ]) {
      expect(
        () => validateExternalTree(v, message: true),
        throwsFormatException,
      );
    }
  });
  LuaInvocation invitation({bool active = true, bool interactive = true}) =>
      LuaInvocation(
        method: 'message.share',
        args: const {
          'payload': {'count': 3},
        },
        permissions: const {'message.send'},
        scriptId: 'sender',
        scope: 'isolated',
        interactive: interactive,
        directory: Directory.systemTemp,
        library: (_) async => {},
        isActive: () => active,
      );
  test('stale or background cannot start transfer', () async {
    for (final c in [
      invitation(active: false),
      invitation(interactive: false),
    ]) {
      await expectLater(
        runLuaExternal(c, recipients: const {}),
        throwsStateError,
      );
    }
  });
  testWidgets('handoff is addressed and confirmed, never automatic', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(navigatorKey: Get.key, home: const Scaffold()),
    );
    final seen = <Object>[];
    final pending = runLuaExternal(
      invitation(),
      recipients: {
        'receiver': (value) {
          seen.add(value);
          return true;
        },
      },
    );
    await tester.pumpAndSettle();
    expect(seen, isEmpty);
    expect(find.text('{"count":3}'), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('receiver').last);
    await tester.pumpAndSettle();
    expect(seen, isEmpty);
    await tester.tap(find.text('转交'));
    await tester.pumpAndSettle();
    expect(await pending, {'sent': true});
    expect(seen, [
      {'count': 3},
    ]);
  });
  test('nested data survives projection, switching revokes access', () async {
    final root = await Directory.systemTemp.createTemp('lua-handoff-');
    final events = <Object>[];
    final host = LuaService.forTesting((source, hook, input) async {
      if (hook.isEmpty) {
        return {
          'api': 1,
          'name': 'receiver',
          'id': 'receiver',
          'permissions': ['message.receive'],
          'hooks': ['event'],
          'events': ['message.received'],
        };
      }
      events.add(input['payload']!);
      return {};
    });
    try {
      await host.init(root.path);
      host.bindLibrary(scope: 'a', read: (_) async => {});
      await host.save('receiver');
      await host.setEnabled('receiver', true, approved: true);
      const payload = {
        'sender': 'test',
        'data': {
          'count': [3],
        },
      };
      host.emit('message.received', payload);
      await Future<void>.delayed(Duration.zero);
      expect(events, isEmpty);
      await host.call('receiver', 'event', {
        'event': 'message.received',
        'payload': payload,
      });
      expect(events, [payload]);
      host.bindLibrary(scope: 'b', read: (_) async => {});
      expect(host.active('event'), isEmpty);
      await expectLater(host.setEnabled('receiver', true), throwsStateError);
    } finally {
      await host.shutdown();
      host.dispose();
      await root.delete(recursive: true);
    }
  });
}
