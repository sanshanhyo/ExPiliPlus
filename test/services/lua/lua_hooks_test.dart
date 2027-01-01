import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/models/model_rec_video_item.dart';
import 'package:yuri/pages/studio/studio_editor.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/services/lua/lua_playback.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/services/lua/lua_video_hooks.dart';

void main() {
  test('layout import stores script IDs, never script code or grants', () {
    final layout = StudioLayout.fromMap(const {
      'sidebar': {
        'items': [
          'history',
          'lua:fixture.widget',
          'lua:bad/id',
          'lua:abc#1',
          'lua:',
          'lua:3',
        ],
      },
      'player': {
        'items': ['play', 'lua:abc', 'fullscreen'],
      },
    });
    expect(layout.items(.sidebar), ['history', 'lua:fixture.widget']);
    expect(StudioLayout.fromMap(layout.toMap()).toMap(), layout.toMap());
    final live = layout.projectScripts(
      (area) => area == .sidebar ? {'lua:fixture.widget'} : {},
    );
    expect(live.items(.sidebar), ['history', 'lua:fixture.widget']);
    expect(live.items(.player), ['play', 'fullscreen']);
    expect(layout.items(.player), ['play', 'lua:abc', 'fullscreen']);
    expect(StudioLayout.repeatable(.home, 'lua:fixture.widget'), isFalse);
  });

  test(
    'deactivation collapses empty groups without mutating the saved profile',
    () {
      final tree = StudioGroup(
        horizontal: false,
        children: [
          'header',
          StudioGroup(
            horizontal: true,
            children: const ['lua:fixture.widget', 'recent'],
          ),
          'feed',
        ],
      );
      final layout = const StudioLayout().withTree(tree);
      final live = layout.projectScripts((_) => {});
      expect(live.tree(.home).children, ['header', 'recent', 'feed']);
      expect(layout.tree(.home).depth, 2);
      expect(
        layout
            .projectScripts((_) => {'lua:fixture.widget'})
            .tree(.home)
            .toMap(),
        tree.toMap(),
      );
    },
  );

  test('filter mask must be a full list of booleans', () {
    const list = [1, 2, 3];
    expect(applyLuaMask(list, [false, true, true]), [2, 3]);
    expect(applyLuaMask(list, [false, false]), same(list));
    expect(applyLuaMask(list, [1, true, false]), same(list));
    expect(applyLuaMask(list, null), same(list));
  });

  test('only public video attributes reach Lua; duplicate cards share bounded batches', () async {
    final video = RcmdVideoItemModel.fromJson({
      'id': 42,
      'title': 'Example',
      'duration': 75,
      'owner': {'name': 'private'},
      'stat': {'view': 42},
      'uri': 'sensitive',
      'is_followed': 1,
    });
    final metadata = luaPublicVideo(video);
    final calls = <int>[];
    final queue = LuaBadgeQueue((id, hook, data) async {
      final values = data['videos'] as List;
      calls.add(values.length);
      expect(
        (values.first as Map).keys,
        unorderedEquals(['title', 'views', 'coins', 'duration']),
      );
      return [for (final v in values) v['title']];
    }, () => 1);
    final first = queue.request('demo', metadata);
    expect(queue.request('demo', metadata), same(first));
    final many = [
      for (var i = 1; i < 35; i++)
        queue.request('demo', (title: '$i', duration: 10, views: 1, coins: 0)),
    ];
    expect(await first, 'Example');
    expect((await Future.wait(many)).last, '34');
    expect(calls, [32, 3]);
    expect(queue.request('demo', metadata), same(first));
  });

  test(
    'stale and invalid badges cannot replace a later configuration',
    () async {
      final worker = Completer<Object?>();
      var revision = 0;
      final queue = LuaBadgeQueue((_, _, _) => worker.future, () => revision);
      const video = (title: 'x', duration: 5, views: 10, coins: 0);
      final request = queue.request('demo', video);
      await Future<void>.delayed(Duration.zero);
      revision++;
      worker.complete(['stale']);
      expect(await request, '');
      final invalid = LuaBadgeQueue((_, _, _) async => ['a', 'b'], () => 0);
      expect(await invalid.request('demo', video), '');
    },
  );

  test('player ignores unbounded rates and validates transport actions', () {
    final invalid = LuaPlaybackCommand.parse({
      'speed': double.nan,
      'seek': double.infinity,
      'play': 'true',
    }, const Duration(seconds: 40));
    expect(invalid.speed, isNull);
    expect(invalid.play, isNull);
    expect(invalid.seek, isNull);
    expect(
      LuaPlaybackCommand.parse({'seek': 200}, const Duration(seconds: 40)).seek,
      const Duration(seconds: 40),
    );
    expect(
      LuaPlaybackCommand.parse({'speed': 99}, Duration.zero).speed,
      isNull,
    );
    expect(
      LuaPlaybackCommand.parse({'seek': -9}, const Duration(seconds: 40)).seek,
      Duration.zero,
    );
  });

  test('a replaced player source cancels remaining actions', () async {
    final log = <String>[];
    final command = LuaPlaybackCommand.parse({
      'speed': 1.5,
      'seek': 8,
      'play': true,
      'toast': 'test',
    }, const Duration(seconds: 40));
    await command.apply(
      current: () => log.isEmpty,
      rate: (speed) async => log.add('$speed'),
      jump: (position) async => log.add('$position'),
      playback: (value) async => log.add('$value'),
      notify: log.add,
    );
    expect(log, ['1.5']);
  });

  testWidgets(
    'a saved local extension can be added, hidden and re-enabled without losing its slot',
    (tester) async {
      final service = LuaService.instance;
      final dir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('yuri-lua-hooks-'),
      );
      addTearDown(() => dir!.delete(recursive: true));
      final store = await Hive.openBox<dynamic>(
        'lua-layout-test',
        bytes: Uint8List(0),
      );
      addTearDown(store.close);
      await tester.runAsync(() async {
        final file = File('${dir!.path}/lua/v1.json');
        await file.parent.create(recursive: true);
        await file.writeAsString(
          jsonEncode({
            'fixture.widget': {
              'source': 'fixture',
              'manifest': {
                'api': 1,
                'id': 'fixture.widget',
                'name': 'Fixture',
                'hooks': ['widget'],
              },
            },
          }),
        );
        await service.init(dir.path);
        await service.setEnabled('fixture.widget', true);
      });
      StudioLayout.attach(store);
      expect(StudioArea.home.scriptBlocks.keys, contains('lua:fixture.widget'));
      await tester.binding.setSurfaceSize(const Size(1400, 920));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const StudioEditor(),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final toggle = find.byKey(
        const ValueKey('studio-toggle-lua:fixture.widget'),
      );
      final list = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      list.position.jumpTo(list.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(toggle, findsOneWidget);
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('studio-piece-lua:fixture.widget')),
        findsOneWidget,
      );
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(StudioLayout.current.items(.home), contains('lua:fixture.widget'));
      await tester.runAsync(() => service.setEnabled('fixture.widget', false));
      expect(
        StudioLayout.current.items(.home),
        isNot(contains('lua:fixture.widget')),
      );
      expect(
        StudioLayout.profiles.active.items(.home),
        contains('lua:fixture.widget'),
      );
      await tester.runAsync(() => service.setEnabled('fixture.widget', true));
      expect(StudioLayout.current.items(.home), contains('lua:fixture.widget'));
    },
  );
}
