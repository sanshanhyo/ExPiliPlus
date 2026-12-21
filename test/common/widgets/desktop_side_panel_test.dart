import 'dart:async';

import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _PanelController extends GetxController {}

class _SettingsBox extends Fake implements Box<dynamic> {
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => defaultValue;
}

Widget _app(WidgetBuilder builder, {ScrollController? backgroundController}) =>
    GetMaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      getPages: [
        GetPage(
          name: '/expanded',
          page: () => Scaffold(
            body: Text('Expanded ${Get.arguments}'),
          ),
        ),
      ],
      home: Scaffold(
        body: Builder(
          builder: (context) => Column(
            children: [
              TextButton(
                onPressed: () => unawaited(
                  showDesktopSidePanel(
                    context,
                    routeName: '/testPanel',
                    builder: builder,
                  ),
                ),
                child: const Text('Open panel'),
              ),
              Expanded(
                child: ListView.builder(
                  controller: backgroundController,
                  itemExtent: 40,
                  itemCount: 30,
                  itemBuilder: (_, index) => Text('Background $index'),
                ),
              ),
            ],
          ),
        ),
      ),
    );

Widget _panel(BuildContext context, String title, {Widget? body}) {
  final scope = DesktopSidePanelScope.maybeOf(context)!;
  return Scaffold(
    appBar: AppBar(
      title: Text(title),
      automaticallyImplyLeading: false,
      leading: scope.canGoBack ? scope.leading(context) : null,
      actions: [if (!scope.canGoBack) scope.leading(context)],
    ),
    body: body,
  );
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('Open panel'));
  await tester.pumpAndSettle();
}

void main() {
  test('panel widths fit narrow windows and preserve wide profile layouts', () {
    expect(desktopPanelWidth(320, halfWidth: true), 320);
    expect(desktopPanelWidth(650, halfWidth: true), 390);
    expect(desktopPanelWidth(1440, halfWidth: true), 720);
    expect(desktopPanelWidth(1440, halfWidth: false), 390);
  });
  setUpAll(() => GStorage.setting = _SettingsBox());
  tearDown(Get.reset);

  testWidgets('expand opens the original route with the selected tab', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app((context) {
        Get.put(_PanelController());
        return Scaffold(
          appBar: AppBar(
            title: DesktopPanelTitle(
              '/expanded',
              arguments: () => 2,
              child: const Text('Favorites'),
            ),
          ),
        );
      }),
    );
    await _open(tester);
    await tester.tap(find.byIcon(Icons.open_in_full_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Expanded 2'), findsOneWidget);
    expect(Get.isRegistered<_PanelController>(), isFalse);
    expect(openDesktopSidePanels.value, 0);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(find.text('Open panel'), findsOneWidget);
  });

  testWidgets(
    'docks at the right edge and keeps the background scroll offset',
    (
      tester,
    ) async {
      final background = ScrollController();
      addTearDown(background.dispose);
      final panel = find.byKey(const ValueKey('panel'));

      await tester.pumpWidget(
        _app(
          (context) => KeyedSubtree(
            key: const ValueKey('panel'),
            child: _panel(context, 'Panel root'),
          ),
          backgroundController: background,
        ),
      );
      background.jumpTo(250);
      await _open(tester);

      final width =
          tester.view.physicalSize.width / tester.view.devicePixelRatio;
      expect(tester.getRect(panel).right, width);
      expect(tester.getSize(panel).width, 390);
      expect(MediaQuery.sizeOf(tester.element(panel)).width, 390);
      await tester.tapAt(const Offset(40, 150));
      await tester.pumpAndSettle();

      expect(panel, findsNothing);
      expect(background.offset, 250);
    },
  );

  testWidgets('nested pages stay in the panel and return typed results', (
    tester,
  ) async {
    bool? changed;
    await tester.pumpWidget(
      _app((context) {
        final scope = DesktopSidePanelScope.maybeOf(context)!;
        return _panel(
          context,
          'Panel root',
          body: TextButton(
            onPressed: () async {
              changed = await scope.push<bool>(
                (context) => _panel(
                  context,
                  'Panel detail',
                  body: TextButton(
                    onPressed: () =>
                        DesktopSidePanelScope.maybeOf(context)!.back(true),
                    child: const Text('Save change'),
                  ),
                ),
              );
            },
            child: const Text('Open detail'),
          ),
        );
      }),
    );
    await _open(tester);
    await tester.tap(find.text('Open detail'));
    await tester.pumpAndSettle();
    expect(find.text('Panel detail'), findsOneWidget);
    expect(find.text('Open panel'), findsOneWidget);
    await tester.tap(find.text('Save change'));
    await tester.pumpAndSettle();
    expect(changed, true);
    expect(find.text('Panel root'), findsOneWidget);

    await tester.tap(find.text('Open detail'));
    await tester.pumpAndSettle();
    // The desktop keyboard handler routes Escape through the root navigator.
    await Get.key.currentState!.maybePop();
    await tester.pumpAndSettle();
    expect(changed, isNull);
    expect(find.text('Panel root'), findsOneWidget);
    await Get.key.currentState!.maybePop();
    await tester.pumpAndSettle();
    expect(find.text('Panel root'), findsNothing);
  });

  testWidgets('back first leaves the panel selection state', (tester) async {
    var selecting = true;
    await tester.pumpWidget(
      _app(
        (_) => StatefulBuilder(
          builder: (context, setState) => PopScope(
            canPop: !selecting,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop && selecting) setState(() => selecting = false);
            },
            child: _panel(context, selecting ? 'Selecting' : 'Panel root'),
          ),
        ),
      ),
    );
    await _open(tester);
    await Get.key.currentState!.maybePop();
    await tester.pumpAndSettle();
    expect(find.text('Panel root'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Panel root'), findsNothing);
  });

  testWidgets('closing the panel disposes GetX controllers from every level', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app((context) {
        Get.put(_PanelController(), tag: 'root');
        final scope = DesktopSidePanelScope.maybeOf(context)!;
        return _panel(
          context,
          'Panel root',
          body: Column(
            children: [
              TextButton(
                onPressed: () => scope.push<void>((context) {
                  Get.put(_PanelController(), tag: 'detail');
                  return _panel(context, 'Panel detail');
                }),
                child: const Text('Open detail'),
              ),
              TextButton(
                onPressed: () async {
                  await Navigator.of(context, rootNavigator: true).push<void>(
                    MaterialPageRoute(
                      builder: (_) => const Scaffold(body: Text('Fullscreen')),
                    ),
                  );
                  // Returning from a full page lets the root GetX observer
                  // attribute subsequent lazy allocations to the panel route.
                  Get.put(_PanelController(), tag: 'lazy');
                },
                child: const Text('Open fullscreen'),
              ),
            ],
          ),
        );
      }),
    );
    await _open(tester);
    await tester.tap(find.text('Open fullscreen'));
    await tester.pumpAndSettle();
    expect(find.text('Fullscreen'), findsOneWidget);
    Get.key.currentState!.pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open detail'));
    await tester.pumpAndSettle();
    expect(Get.isRegistered<_PanelController>(tag: 'root'), isTrue);
    expect(Get.isRegistered<_PanelController>(tag: 'detail'), isTrue);
    expect(Get.isRegistered<_PanelController>(tag: 'lazy'), isTrue);
    await tester.tapAt(const Offset(40, 150));
    await tester.pumpAndSettle();
    expect(find.text('Panel detail'), findsNothing);
    expect(Get.isRegistered<_PanelController>(tag: 'root'), isFalse);
    expect(Get.isRegistered<_PanelController>(tag: 'detail'), isFalse);
    expect(Get.isRegistered<_PanelController>(tag: 'lazy'), isFalse);
  });

  testWidgets('fits narrow windows and runs an action after dismissal', (
    tester,
  ) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(320, 340);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var closed = 0;

    await tester.pumpWidget(
      _app((context) {
        final scope = DesktopSidePanelScope.maybeOf(context)!;
        return _panel(
          context,
          'Panel root',
          body: TextButton(
            onPressed: () => scope.close(() => closed++),
            child: const Text('Finish'),
          ),
        );
      }),
    );
    await _open(tester);
    expect(
      MediaQuery.sizeOf(tester.element(find.text('Panel root'))).width,
      320,
    );
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(find.text('Panel root'), findsNothing);
    expect(closed, 1);
    expect(tester.takeException(), isNull);
  });
}
