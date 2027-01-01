import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri_runtime/lua_ui_contract.dart';
import 'package:yuri_runtime_ui/yuri_runtime_ui.dart';

class _Host extends ChangeNotifier implements LuaSurfaceHost {
  _Host(this.label);
  final String label;
  int? revision = 0;
  int reads = 0;
  Completer<Object?>? pending;
  Completer<void>? action;
  bool Function()? isBound;
  final events = <(String, String, Map<String, Object>)>[];

  @override
  Listenable get changes => this;

  @override
  Object? token(String id) => revision;

  @override
  String? title(String id, {required bool page}) =>
      revision == null ? null : label;

  @override
  Future<Object?> render(String id, {required bool page}) async {
    ++reads;
    if (pending case final job?) return job.future;
    if (revision == null) return null;
    return {
      'type': 'column',
      'children': [
        {'type': 'text', 'text': '$id/$revision'},
        {
          'type': 'button',
          'text': page ? 'Page' : 'Open',
          'action': page ? 'page.action' : 'open',
        },
        {'type': 'button', 'text': 'Select', 'action': 'pick'},
        {
          'type': 'dialog',
          'text': 'Popup',
          'ownerLabel': 'Untrusted title',
          'child': {'type': 'badge', 'text': 'Details'},
        },
      ],
    };
  }

  @override
  Future<void> dispatch(
    String id,
    String action,
    Map<String, Object> input, {
    required bool Function() stillCurrent,
  }) async {
    isBound = stillCurrent;
    events.add((id, action, input));
    await this.action?.future;
  }

  void update(int? value) {
    revision = value;
    notifyListeners();
  }
}

Widget _app(Widget child, {TargetPlatform? platform}) => MaterialApp(
  theme: ThemeData(brightness: Brightness.dark, platform: platform),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  for (final platform in const [
    TargetPlatform.iOS,
    TargetPlatform.android,
    TargetPlatform.windows,
    TargetPlatform.macOS,
  ]) {
    testWidgets(
      'host owns page identity and action dispatch on ${platform.name}',
      (tester) async {
        final host = _Host('Host ${platform.name}');
        addTearDown(host.dispose);
        await tester.pumpWidget(
          _app(
            LuaSurface(id: 'item', host: host),
            platform: platform,
          ),
        );
        await tester.pumpAndSettle();
        expect(host.reads, 1);
        host.update(0);
        await tester.pump();
        expect(host.reads, 1);
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(find.text(host.label), findsOneWidget);
        expect(host.events, isEmpty);
        await tester.tap(find.text('Page'));
        await tester.pumpAndSettle();
        expect(host.events.single.$1, 'item');
        expect(host.events.single.$2, 'page.action');
        expect(host.events.single.$3, {'input': 'tap'});
        await tester.tap(find.byType(CloseButton));
        await tester.pumpAndSettle();
        expect(host.isBound!(), isFalse);
      },
    );
  }

  testWidgets('stale models cannot update a replaced host', (tester) async {
    final slow = _Host('Old')..pending = Completer<Object?>();
    final next = _Host('New');
    addTearDown(slow.dispose);
    addTearDown(next.dispose);
    await tester.pumpWidget(_app(LuaSurface(host: slow, id: 'old')));
    await tester.pumpWidget(_app(LuaSurface(host: next, id: 'new')));
    await tester.pumpAndSettle();
    slow.pending!.complete({'type': 'text', 'text': 'stale'});
    slow.update(1);
    await tester.pumpAndSettle();
    expect(find.text('stale'), findsNothing);
    expect(find.text('new/0'), findsOneWidget);
    expect(slow.reads, 1);
    expect(next.reads, 1);
  });

  testWidgets(
    'popup attribution comes from the host and is removed on revoke',
    (tester) async {
      final host = _Host('Approved source');
      addTearDown(host.dispose);
      await tester.pumpWidget(_app(LuaSurface(host: host, id: 'item')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Popup'));
      await tester.pumpAndSettle();
      expect(find.text('Approved source'), findsOneWidget);
      expect(find.text('Untrusted title'), findsNothing);
      expect(find.text('Details'), findsOneWidget);
      host.update(null);
      await tester.pumpAndSettle();
      expect(find.text('Details'), findsNothing);
      expect(find.text('Select'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('changing plugin revokes pending actions and old callbacks', (
    tester,
  ) async {
    final host = _Host('Same host')..action = Completer<void>();
    addTearDown(host.dispose);
    await tester.pumpWidget(_app(LuaSurface(host: host, id: 'a')));
    await tester.pumpAndSettle();
    final oldAction = tester.widget<LuaBody>(find.byType(LuaBody)).onAction!;
    await tester.tap(find.text('Select'));
    await tester.pump();
    expect(host.isBound!(), isTrue);
    await tester.pumpWidget(_app(LuaSurface(host: host, id: 'b')));
    await tester.pumpAndSettle();
    expect(host.isBound!(), isFalse);
    oldAction('late', const {});
    expect(host.events.length, 1);
    host.action!.complete();
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    expect(host.events.last.$1, 'b');
    expect(host.events.last.$2, 'pick');
  });

  testWidgets('bounded UI handles invalid actions and caps children', (
    tester,
  ) async {
    final input = <(String, Map<String, Object>)>[];
    await tester.pumpWidget(
      _app(
        SingleChildScrollView(
          child: LuaBody(
            model: {
              'type': 'column',
              'children': [
                const {
                  'type': 'button',
                  'text': 'Blocked',
                  'action': 'bad\nvalue',
                },
                const {'type': 'button', 'text': 'Allowed', 'action': 'go'},
                const {'type': 'image', 'data': 'file:///not-a-local-image'},
                const {
                  'type': 'canvas',
                  'commands': [
                    {'op': 'line', 'x': .5},
                  ],
                },
                const {
                  'type': 'chart',
                  'values': [3, 2, -1],
                },
                ...List.filled(100, {'type': 'text', 'text': 'row'}),
              ],
            },
            onAction: (id, value) => input.add((id, value)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Blocked'));
    expect(input, isEmpty);
    await tester.tap(find.text('Allowed'));
    expect(input.single.$1, 'go');
    expect(find.byType(Image), findsNothing);
    expect(
      find.text('row', skipOffstage: false),
      findsNWidgets(luaUiLimits['maxChildren']! - 5),
    );
    expect(
      find.descendant(
        of: find.byType(LuaBody),
        matching: find.byType(CustomPaint),
      ),
      findsAtLeastNWidgets(2),
    );
  });
}
