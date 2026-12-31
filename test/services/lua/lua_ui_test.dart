import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/services/lua/lua_input.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/services/lua/lua_surface.dart';
import 'package:yuri/services/lua/lua_ui_contract.dart';
import 'package:yuri/utils/desktop_shortcuts.dart';

void main() {
  final events = <Map<String, Object>>[];
  setUp(events.clear);

  Future<void> show(WidgetTester tester, Map model) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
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
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  }

  testWidgets('bounded canvas, signed chart and grid adapt to narrow layouts', (
    tester,
  ) async {
    await show(tester, {
      'type': 'grid',
      'columns': 2,
      'children': [
        {
          'type': 'chart',
          'values': [-15, 2, 0, 8, -3],
        },
        {
          'type': 'chart',
          'kind': 'bar',
          'values': [0, 0],
        },
        {
          'type': 'canvas',
          'commands': [
            {'op': 'rect', 'width': .5, 'height': 1, 'color': '#F0F0FF'},
            {'op': 'line', 'x': .25, 'y': 0, 'x2': .75, 'y2': 1},
            {'op': 'circle', 'x': .5, 'y': .5, 'radius': .2},
            {'op': 'unknown'},
          ],
        },
        {
          'type': 'stack',
          'children': [
            {'type': 'icon', 'name': 'favorite'},
            {'type': 'text', 'text': 'layer'},
          ],
        },
      ],
    });
    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
    final paint = find.descendant(
      of: find.byType(LuaBody),
      matching: find.byType(CustomPaint),
    );
    expect(paint, findsNWidgets(3));
    expect(tester.getSize(paint.first).width, 156);
    expect(
      tester.getTopLeft(paint.first).dy,
      tester.getTopLeft(paint.at(1)).dy,
    );
    expect(
      tester.getTopLeft(paint.last).dy,
      greaterThan(tester.getTopLeft(paint.first).dy),
    );
  });

  testWidgets('only bounded embedded PNGs reach image widgets', (tester) async {
    const png =
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
    final oversized = base64Decode(png)..[18] = 3;
    await show(tester, {
      'type': 'row',
      'children': [
        {'type': 'image', 'data': 'https://example.invalid/image.png'},
        {'type': 'image', 'data': base64Encode(oversized)},
        {'type': 'image', 'data': png, 'width': 48, 'height': 48},
        {'type': 'image', 'data': png, 'width': 56, 'height': 56},
        {'type': 'image', 'data': png, 'width': 64, 'height': 64},
      ],
    });
    final images = find.byType(Image);
    expect(images, findsNWidgets(2));
    expect(tester.widget<Image>(images.first).image, isA<MemoryImage>());
    expect(tester.getSize(images.first), const Size.square(48));
  });

  testWidgets('gesture coordinates stay local to plugin and validate actions', (
    tester,
  ) async {
    await show(tester, const {
      'type': 'gesture',
      'tap': 'pick',
      'secondaryTap': 'back',
      'swipeLeft': 'next',
      'child': {'type': 'icon', 'size': 64, 'name': 'play'},
    });
    final icon = find.byIcon(Icons.play_arrow_rounded);
    await tester.tap(icon);
    expect(events.single, {'action': 'pick', 'input': 'tap', 'x': .5, 'y': .5});
    await tester.tap(
      icon,
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    expect(events.last['action'], 'back');
    await tester.drag(icon, const Offset(-140, 0));
    expect(events.last['action'], 'next');
    expect(events.last['x'], 0);
    await tester.tapAt(const Offset(1, 1));
    expect(events.length, 3);
  });

  testWidgets('controls submit only on commit, not on typing', (tester) async {
    await show(tester, const {
      'type': 'list',
      'children': [
        {
          'type': 'switch',
          'text': 'Switch',
          'action': 'toggle',
          'value': false,
        },
        {'type': 'slider', 'value': 0, 'min': 0, 'max': 10, 'action': 'move'},
        {'type': 'input', 'text': 'Field', 'action': 'edit'},
      ],
    });
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(events.single, {
      'action': 'toggle',
      'input': 'change',
      'value': true,
    });
    await tester.tap(find.byType(Slider));
    await tester.pumpAndSettle();
    expect(events.last['action'], 'move');
    expect(events.last['value'], closeTo(5, .1));
    final n = events.length;
    await tester.enterText(find.byType(TextFormField), '文字');
    expect(events.length, n);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(events.last, {'action': 'edit', 'input': 'submit', 'value': '文字'});
  });

  testWidgets('node and child limits do not expand unbounded content', (
    tester,
  ) async {
    await show(tester, {
      'type': 'column',
      'children': List.filled(100, {'type': 'text', 'text': 'item'}),
    });
    expect(
      find.text('item', skipOffstage: false),
      findsNWidgets(luaUiLimits['maxChildren']!),
    );
  });

  testWidgets(
    'user-assigned keyboard triggers respect app bindings and text input',
    (tester) async {
      final temp = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('yuri-binding-'),
      ))!;
      addTearDown(() => temp.delete(recursive: true));
      final fired = <Map>[];
      final host = LuaService.forTesting((s, h, d) async {
        if (h.isEmpty) {
          return {
            'api': 1,
            'id': 'local',
            'name': 'Test',
            'hooks': ['action'],
            'shortcuts': [
              {'id': 'hit', 'label': 'Action'},
            ],
          };
        }
        fired.add(d);
        return null;
      });
      addTearDown(host.dispose);
      const f8 = DesktopShortcutChord(LogicalKeyboardKey.f8);
      final input = LuaInput(host);
      await tester.runAsync(() async {
        await host.init(temp.path);
        await host.save('v1');
        await host.setEnabled('local', true);
        await input.attach(temp.path);
        final script = host.scripts.last;
        expect(
          input.available(script, 'hit', DesktopShortcut.refresh.chord),
          isFalse,
        );
        expect(
          input.available(script, 'hit', DesktopShortcut.playPause.chord),
          isFalse,
        );
        expect(
          input.available(
            script,
            'hit',
            const DesktopShortcutChord(LogicalKeyboardKey.keyB),
          ),
          isFalse,
        );
        await input.assign(script, 'hit', f8);
        expect(input.available(host.scripts.first, LuaInput.page, f8), isFalse);
      });
      input.dispose();
      final active = LuaInput(host);
      addTearDown(active.dispose);
      await tester.runAsync(() => active.attach(temp.path));
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: TextField())),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.f8);
      await tester.pumpAndSettle();
      expect(fired.single['input'], 'shortcut');
      expect(fired.single['action'], 'hit');
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.f8);
      expect(fired, hasLength(1));
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await host.setEnabled('local', false);
      });
      await tester.sendKeyEvent(LogicalKeyboardKey.f8);
      expect(fired, hasLength(1));
      await tester.runAsync(() async {
        await host.save('v2', replaceId: 'local');
        await host.setEnabled('local', true);
      });
      expect(active.chord(host.scripts.last, 'hit'), isNull);
    },
  );
}
