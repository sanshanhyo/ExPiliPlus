import 'dart:async';

import 'package:ex_piliplus/common/widgets/ios_liquid_glass_bottom_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _viewType = 'expiliplus/liquid_glass_bottom_bar';
const _capability = MethodChannel(_viewType);
const _destinations = [
  (id: 'mine', label: '我的'),
  (id: 'home', label: '首页'),
  (id: 'dynamics', label: '动态'),
];

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  final created = <int, Map<Object?, Object?>>{};
  final updates = <int, Map<Object?, Object?>>{};

  Future<void> sendNative(int id, String method, [Object? arguments]) async {
    final done = Completer<void>();
    messenger.handlePlatformMessage(
      '$_viewType/$id',
      const StandardMethodCodec().encodeMethodCall(
        MethodCall(method, arguments),
      ),
      (_) => done.complete(),
    );
    await done.future;
  }

  Widget app({
    List<({String id, String label})> destinations = _destinations,
    int selectedIndex = 1,
    bool showSearch = true,
    int badgeCount = 5,
    bool badgeDot = true,
    Brightness brightness = Brightness.light,
    ValueChanged<int>? onSelected,
    VoidCallback? onSearch,
  }) => MaterialApp(
    theme: ThemeData(brightness: brightness),
    home: Scaffold(
      bottomNavigationBar: IosLiquidGlassBottomBar(
        destinations: destinations,
        selectedIndex: selectedIndex,
        onDestinationSelected: onSelected ?? (_) {},
        showSearch: showSearch,
        searchLabel: '搜索',
        onSearch: onSearch ?? () {},
        badgeCount: badgeCount,
        badgeDot: badgeDot,
        fallback: const Text('Flutter fallback'),
      ),
    ),
  );

  setUp(() {
    created.clear();
    updates.clear();
    messenger.setMockMethodCallHandler(_capability, (_) async => true);
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
      call,
    ) async {
      if (call.method == 'create') {
        final args = call.arguments as Map<Object?, Object?>;
        final id = args['id'] as int;
        created[id] = const StandardMessageCodec().decodeMessage(
          ByteData.sublistView(args['params'] as Uint8List),
        ) as Map<Object?, Object?>;
        messenger.setMockMethodCallHandler(
          MethodChannel('$_viewType/$id'),
          (call) async {
            if (call.method == 'update') {
              updates[id] = call.arguments as Map<Object?, Object?>;
            }
            return null;
          },
        );
      }
      return null;
    });
  });

  tearDown(() {
    messenger
      ..setMockMethodCallHandler(_capability, null)
      ..setMockMethodCallHandler(SystemChannels.platform_views, null);
    for (final id in created.keys) {
      messenger.setMockMethodCallHandler(MethodChannel('$_viewType/$id'), null);
    }
  });

  testWidgets(
    'unsupported and missing native capability preserve Flutter bar',
    (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      messenger.setMockMethodCallHandler(_capability, (_) async => false);
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.text('Flutter fallback'), findsOneWidget);
      expect(created, isEmpty);

      await tester.pumpWidget(const SizedBox());
      messenger.setMockMethodCallHandler(_capability, null);
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.text('Flutter fallback'), findsOneWidget);
      expect(created, isEmpty);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'separate left search preserves reordered and repeated tab taps',
    (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final selections = <int>[];
      var searches = 0;
      await tester.pumpWidget(
        app(onSelected: selections.add, onSearch: () => searches++),
      );
      await tester.pumpAndSettle();
      final tabs = created.keys.singleWhere(
        (id) => created[id]!['role'] == 'tabs',
      );
      final search = created.keys.singleWhere(
        (id) => created[id]!['role'] == 'search',
      );
      expect(created[tabs]!['selectedId'], 'home');
      expect(created[tabs]!['items'], [
        {'id': 'mine', 'label': '我的'},
        {'id': 'home', 'label': '首页'},
        {'id': 'dynamics', 'label': '动态'},
      ]);
      final views = tester
          .widgetList<UiKitView>(find.byType(UiKitView))
          .toList();
      expect((views.first.creationParams! as Map)['role'], 'search');
      final searchRect = tester.getRect(find.byWidget(views.first));
      final tabsRect = tester.getRect(find.byWidget(views.last));
      expect(tabsRect.left - searchRect.right, 12);
      expect(tabsRect.right, lessThanOrEqualTo(304));

      await sendNative(tabs, 'select', 'dynamics');
      await sendNative(tabs, 'select', 'dynamics');
      await sendNative(tabs, 'select', 'home');
      await sendNative(tabs, 'select', 'removed');
      await sendNative(search, 'search');
      await sendNative(tabs, 'search');
      expect(selections, [2, 2, 1]);
      expect(searches, 1);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'live search toggle keeps tab identity and updates native state',
    (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      final tabs = created.keys.singleWhere(
        (id) => created[id]!['role'] == 'tabs',
      );
      await tester.pumpWidget(
        app(
          selectedIndex: 2,
          showSearch: false,
          badgeCount: 9,
          badgeDot: false,
          brightness: Brightness.dark,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(UiKitView), findsOneWidget);
      expect(created.length, 2);
      expect(updates[tabs]!['selectedId'], 'dynamics');
      expect(updates[tabs]!['badgeCount'], 9);
      expect(updates[tabs]!['badgeDot'], false);
      expect(updates[tabs]!['isDark'], true);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        app(destinations: [_destinations[1]], selectedIndex: 0),
      );
      await tester.pumpAndSettle();
      expect(find.byType(UiKitView), findsNWidgets(2));
      expect(updates[tabs]!['items'], [
        {'id': 'home', 'label': '首页'},
      ]);
      expect(updates[tabs]!['selectedId'], 'home');
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
