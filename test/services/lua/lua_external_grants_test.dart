import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' show Get, GetNavigation;
import 'package:material_ui/material_ui.dart';
import 'package:yuri/services/lua/lua_contract.dart';
import 'package:yuri/pages/lua/lua_manager.dart';
import 'package:yuri/services/lua/lua_external.dart';
import 'package:yuri/services/lua/lua_invocation.dart';
import 'package:yuri/services/lua/lua_service.dart';

void main() {
  const declaration = {
    'api': 1,
    'id': 'fixture',
    'name': 'fixture',
    'methods': [
      'service.bind',
      'service.bindings',
      'service.readBound',
      'service.revoke',
    ],
    'hooks': ['page', 'action', 'result'],
    'permissions': ['service.read', 'service.bind'],
    'services': [
      {'key': 'prices', 'purpose': '公开报价'},
    ],
  };
  test('only declared services and matching topic subscriptions', () {
    expect(validateLuaManifest(declaration).services, {'prices': '公开报价'});
    for (final changes in [
      {'services': []},
      {
        'permissions': ['service.read'],
      },
      {
        'permissions': ['service.read', 'service.bind', 'history.read'],
      },
      {
        'services': [
          {'key': 'a', 'purpose': 'p', 'url': 'https://example.org/'},
        ],
      },
      {
        'messageTopics': ['general'],
      },
    ]) {
      expect(
        () => validateLuaManifest({...declaration, ...changes}),
        throwsFormatException,
      );
    }
    expect(
      () => validateLuaRequests(
        [
          {
            'id': 'one',
            'method': 'service.readBound',
            'args': {'key': 'prices', 'uri': 'abc'},
          },
        ],
        methods: ['service.readBound'],
      ),
      throwsFormatException,
    );
  });

  testWidgets(
    'exact binding does not auto-fetch; repeats, withdrawal, expiry and rate limits',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(navigatorKey: Get.key, home: const Scaffold()),
      );
      var now = 0;
      final access = LuaExternalAccess(elapsed: () => now);
      final calls = <String>[];
      const address = 'https://api.example.org/snapshot.json';
      Completer<Object>? response;
      Future<dynamic> invoke(String method, {bool interactive = true}) =>
          runLuaExternal(
            LuaInvocation(
              method: method,
              args: method == 'service.bindings'
                  ? const {}
                  : const {'key': 'prices'},
              permissions: {'service.read', 'service.bind'},
              scriptId: 'fixture',
              scope: 'one',
              interactive: interactive,
              directory: Directory.systemTemp,
              library: (_) async => {},
              isActive: () => true,
            ),
            recipients: const {},
            services: const {'prices': '公开报价'},
            access: access,
            loader: (uri, _) async {
              calls.add(uri.toString());
              return response == null ? {'x': 123} : await response.future;
            },
          );

      Future<void> bind() async {
        final result = invoke('service.bind');
        await tester.pumpAndSettle();
        expect(find.text('公开报价'), findsOneWidget);
        await tester.enterText(find.byType(TextField), address);
        await tester.pumpAndSettle();
        await tester.tap(find.text('授权'));
        await tester.pumpAndSettle();
        expect((await result)['binding']['readsLeft'], 12);
      }

      await bind();
      expect(calls, isEmpty);
      final list = await invoke('service.bindings', interactive: false);
      expect(list.toString(), isNot(contains('api.example.org')));
      expect(list.single['secondsLeft'], inInclusiveRange(899, 900));
      await expectLater(
        invoke('service.readBound', interactive: false),
        throwsStateError,
      );
      expect((await invoke('service.readBound'))['data']['x'], 123);
      expect((await invoke('service.readBound'))['bound'], isTrue);
      expect(calls, [address, address]);
      response = Completer();
      final pending = invoke('service.readBound');
      expect(access.revoke('prices'), isTrue);
      response.complete({'x': 999});
      await expectLater(pending, throwsStateError);
      await expectLater(invoke('service.readBound'), throwsStateError);
      now = 60001;
      await bind();
      final tile = LuaBoundResourceTile(
        binding: access.bindings.single,
        title: '公开报价',
        revoke: () {},
      );
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: Get.key,
          home: Scaffold(body: tile),
        ),
      );
      expect(find.textContaining('15 分钟'), findsOneWidget);
      now += 60000;
      await tester.pump(const Duration(minutes: 1));
      expect(find.textContaining('14 分钟'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      now += 839999;
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: Get.key,
          home: Scaffold(body: tile),
        ),
      );
      expect(find.textContaining('1 分钟'), findsOneWidget);
      now++;
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.text('撤销'), findsNothing);
      expect(await invoke('service.readBound'), {'bound': false});
      expect(calls.length, 3);
      expect(access.history.toString(), isNot(contains('api.example.org')));
      expect(access.history.toString(), isNot(contains('123')));
      access.clear();
      expect(access.history, isEmpty);
    },
  );
  test('receipt obeys topic, session mute and account isolation', () async {
    final root = await Directory.systemTemp.createTemp('lua-topic-');
    final seen = <Object>[];
    final host = LuaService.forTesting((source, hook, input) async {
      if (hook.isEmpty) {
        return {
          'api': 1,
          'id': 'target',
          'name': 'target',
          'permissions': ['message.receive'],
          'hooks': ['event'],
          'events': ['message.received'],
          'messageTopics': ['stats.weekly'],
        };
      }
      seen.add(input['payload']!);
      return {};
    });
    try {
      await host.init(root.path);
      host.bindLibrary(scope: 'a', read: (_) async => {});
      await host.save('target');
      await host.setEnabled('target', true, approved: true);
      final access = host.scripts.firstWhere((s) => s.id == 'target').external;
      Future<Object?> deliver(String topic) => host.call('target', 'event', {
        'event': 'message.received',
        'payload': {
          'sender': 'from',
          'topic': topic,
          'data': {'value': 42},
        },
      });
      await deliver('stats.weekly');
      await deliver('unrelated');
      access.setTopic('stats.weekly', false);
      await deliver('stats.weekly');
      expect(seen.length, 1);
      expect(access.history, isNotEmpty);
      host.bindLibrary(scope: 'b', read: (_) async => {});
      expect(access.history, isEmpty);
      await deliver('stats.weekly');
      expect(seen.length, 1);
    } finally {
      await host.shutdown();
      host.dispose();
      await root.delete(recursive: true);
    }
  });
  test('local resources require fresh consent for each account', () async {
    final root = await Directory.systemTemp.createTemp('lua-local-grant-');
    final host = LuaService.forTesting(
      (source, hook, input) async => {
        'api': 1,
        'name': 'test',
        'id': 'test',
        'hooks': ['page'],
        'permissions': [
          'file.choose',
          'media.local',
          'media.frame',
          'media.audio',
          'media.pick',
        ],
      },
    );
    try {
      await host.init(root.path);
      host.bindLibrary(scope: 'first', read: (_) async => {});
      await host.save('test');
      await host.setEnabled('test', true, approved: true);
      expect(host.scripts.firstWhere((s) => s.id == 'test').enabled, isTrue);
      host.bindLibrary(scope: 'second', read: (_) async => {});
      expect(host.scripts.firstWhere((s) => s.id == 'test').enabled, isFalse);
    } finally {
      await host.shutdown();
      host.dispose();
      await root.delete(recursive: true);
    }
  });
}
