import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/services/lua/lua_app_bridge.dart';
import 'package:yuri/services/lua/lua_command_contract.dart';
import 'package:yuri/services/lua/lua_commands.dart';
import 'package:yuri/services/lua/lua_invocation.dart';
import 'package:yuri/services/lua/lua_surface.dart';

void main() {
  final events = <Map<String, Object>>[];
  setUp(events.clear);
  tearDown(() {
    LuaCommandBridge.open = null;
    LuaCommandBridge.notify = null;
    LuaCommandBridge.playback = null;
    LuaCommandBridge.window = null;
    LuaCommandBridge.theme = null;
  });

  Future<void> show(
    WidgetTester tester,
    Map model, {
    double width = 320,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: LuaViewport(
            child: Center(
              child: SizedBox(
                width: width,
                child: SingleChildScrollView(
                  child: LuaBody(
                    model: model,
                    onAction: (id, data) => events.add({'action': id, ...data}),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  }

  testWidgets('bounded form controls commit 1-based indices and tap IDs', (
    tester,
  ) async {
    await show(tester, {
      'type': 'column',
      'children': [
        {
          'type': 'checkbox',
          'action': 'flag',
          'text': 'checkbox',
          'value': false,
        },
        {
          'type': 'choices',
          'action': 'tone',
          'options': ['dark', 'light'],
          'index': 1,
        },
        {
          'type': 'select',
          'action': 'scenario',
          'options': ['today', 'tomorrow'],
        },
        {
          'type': 'tile',
          'icon': 'clock',
          'action': 'play',
          'text': 'tile',
          'subtitle': 'subtitle',
        },
      ],
    });
    await tester.tap(find.byType(Checkbox));
    await tester.tap(find.text('light'));
    await tester.tap(find.text('today'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('tomorrow'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('tile'));
    expect(events, [
      {'action': 'flag', 'input': 'change', 'value': true},
      {'action': 'tone', 'input': 'change', 'value': 2},
      {'action': 'scenario', 'input': 'change', 'value': 2},
      {'action': 'play', 'input': 'tap'},
    ]);
    expect(LuaCommandBridge.theme?['dark'], isTrue);
    expect(LuaCommandBridge.window?['width'], 800);
  });

  testWidgets('tabs preserve children and user opens overlays explicitly', (
    tester,
  ) async {
    await show(tester, {
      'type': 'tabs',
      'labels': ['First', 'Second'],
      'action': 'choose',
      'children': [
        {
          'type': 'details',
          'text': 'Read',
          'children': [
            {'type': 'text', 'text': 'expanded'},
          ],
        },
        {
          'type': 'column',
          'children': [
            for (final kind in ['dialog', 'sheet'])
              {
                'type': kind,
                'text': kind,
                'child': {
                  'type': 'button',
                  'text': 'submit',
                  'action': 'confirm',
                },
              },
          ],
        },
      ],
    });
    expect(find.text('expanded'), findsNothing);
    await tester.tap(find.text('Read'));
    await tester.pumpAndSettle();
    expect(find.text('expanded'), findsOneWidget);
    await tester.tap(find.text('Second'));
    await tester.pumpAndSettle();
    expect(events.single['value'], 2);
    for (final kind in ['dialog', 'sheet']) {
      expect(find.text('submit'), findsNothing);
      await tester.tap(find.text(kind));
      await tester.pumpAndSettle();
      await tester.tap(find.text('submit'));
      expect(events.last['action'], 'confirm');
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(find.text('submit'), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('animations, bounded drawing and tables at mobile width', (
    tester,
  ) async {
    await show(tester, {
      'type': 'scroll',
      'height': 360,
      'children': [
        {
          'type': 'box',
          'color': '#ff5500',
          'gradient': '#8800ff',
          'border': '#ff0000',
          'durationMs': 800,
          'child': {
            'type': 'transform',
            'turns': .1,
            'scale': 1.2,
            'child': {
              'type': 'align',
              'x': -1,
              'child': {
                'type': 'text',
                'text': 'stage',
                'size': 18,
                'bold': true,
              },
            },
          },
        },
        {
          'type': 'table',
          'header': true,
          'rows': [
            ['col1', 'col2', 'col3', 'col4'],
            ['a', 'b'],
          ],
        },
        {
          'type': 'pixels',
          'width': 1,
          'height': 1,
          'rgba': 'AAAA/w==',
          'size': 64,
        },
        {
          'type': 'canvas',
          'commands': [
            for (final kind in ['arc', 'ellipse', 'rounded'])
              {
                'op': kind,
                'x': 0,
                'y': 0,
                'width': 1,
                'height': 1,
                'sweep': .5,
              },
            {
              'op': 'path',
              'points': [.1, .1, .9, .8],
            },
            {
              'op': 'path',
              'points': [0, 1, 2],
            },
            {'op': 'label', 'text': 'ok', 'x': 0, 'y': 0},
          ],
        },
        {
          'type': 'reorder',
          'action': 'order',
          'items': ['foo', 'bar', 'baz'],
        },
      ],
    }, width: 220);
    expect(find.byType(AnimatedScale), findsOneWidget);
    expect(find.byType(Table), findsOneWidget);
    expect(find.byType(ReorderableListView), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(LuaBody),
        matching: find.byType(CustomPaint),
      ),
      findsAtLeastNWidgets(2),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('reorder sends relative list positions instead of host data', (
    tester,
  ) async {
    await show(tester, {
      'type': 'reorder',
      'action': 'sort',
      'items': ['A', 'B', 'C'],
    });
    final gesture = await tester.startGesture(tester.getCenter(find.text('A')));
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 80));
    }
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(events.single, {
      'action': 'sort',
      'input': 'change',
      'value': '1:3',
    });
  });

  test(
    'navigation allows named destinations only and checks live grants',
    () async {
      LuaInvocation invoke(
        String method,
        Map<String, Object?> args, {
        bool active = true,
        bool interactive = true,
        Set<String> grants = const {'ui.navigate'},
      }) => LuaInvocation(
        method: method,
        args: args,
        permissions: grants,
        interactive: interactive,
        scriptId: 'test',
        scope: 'test',
        directory: Directory.systemTemp,
        library: (_) async => {},
        isActive: () => active,
      );
      final routes = <String>[];
      LuaCommandBridge.open = (route) {
        routes.add(route);
        return true;
      };
      for (final name in luaDestinations.keys) {
        expect(await runLuaCommand(invoke('ui.open', {'page': name})), isTrue);
      }
      expect(routes, luaDestinations.values);
      for (final bad in [
        invoke('ui.open', {'page': '/webview'}),
        invoke('ui.open', {'page': 'search', 'url': 'ignored'}),
        invoke('ui.open', {'page': 'history'}, grants: {}),
        invoke('ui.open', {'page': 'history'}, interactive: false),
        invoke('ui.open', {'page': 'history'}, active: false),
        invoke('player.pause', {}, grants: {'video.read', 'player.control'}),
        invoke('ui.notify', {'text': 'new\nline'}, grants: {'ui.notify'}),
      ]) {
        await expectLater(runLuaCommand(bad), throwsA(anything));
      }
      expect(routes.length, luaDestinations.length);
      expect(LuaAppBridge.pageName('/searchResult?keyword=private'), 'search');
      expect(LuaAppBridge.pageName('/webview'), isNull);
      expect(LuaAppBridge.pageName('/loginPage'), isNull);
    },
  );
}
