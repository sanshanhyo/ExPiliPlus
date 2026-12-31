import 'package:yuri/common/widgets/button/desktop_back_button.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/rcmd/controller.dart';
import 'package:yuri/pages/rcmd/widgets/desktop_feed_layout.dart';
import 'package:yuri/pages/rcmd/widgets/desktop_feed_toolbar.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryBox implements Box<dynamic> {
  final data = <dynamic, dynamic>{};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => data[key] ?? defaultValue;

  @override
  bool containsKey(dynamic key) => data.containsKey(key);

  @override
  Future<void> put(dynamic key, dynamic value) async {
    data[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Controller extends RcmdController {
  int previousCount = 0;
  int nextCount = 0;
  int refreshCount = 0;

  @override
  void desktopPrevious() => previousCount++;

  @override
  void desktopNext() => nextCount++;

  @override
  void toTopAndRefresh() => refreshCount++;
}

Future<void> _pumpToolbar(
  WidgetTester tester,
  _Controller controller, {
  bool compact = false,
}) => tester.pumpWidget(
  MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: DesktopFeedToolbar(controller: controller, compact: compact),
      ),
    ),
  ),
);

void main() {
  test('grid avoids undersized cards on narrow and ultrawide windows', () {
    for (final width in [200.0, 290.0, 315.0, 316.0, 768.0, 3840.0]) {
      final layout = DesktopFeedGeometry(
        width: width,
        cardWidth: 190,
        textScaler: TextScaler.noScaling,
      );
      final tileWidth =
          (width - (layout.columns - 1) * DesktopFeedLayout.spacing) /
          layout.columns;
      expect(tileWidth, greaterThanOrEqualTo(150));
      if (width < 316) expect(layout.columns, 1);
      if (width == 3840) expect(layout.columns, greaterThan(16));
    }
  });

  final settings = _MemoryBox();

  setUpAll(() => GStorage.setting = settings);

  setUp(() {
    settings.data
      ..clear()
      ..[SettingBoxKey.recommendCardWidth] = 240.0;
    StudioLayout.attach(settings);
    DesktopFeedLayout.instance.reload();
  });

  test('changing density in Studio leaves both legacy keys alone', () async {
    settings.data[DesktopFeedLayout.preferenceKey] = 320.0;
    StudioLayout.attach(settings);
    final layout = DesktopFeedLayout.instance;
    expect(layout.value, 320);
    await StudioLayout.current.withSize(StudioArea.home, 230).save();
    expect(layout.value, 230);
    expect(settings.data[DesktopFeedLayout.preferenceKey], 320);
    await StudioLayout.current.reset(StudioArea.home).save();
    StudioLayout.attach(settings);
    expect(layout.value, StudioArea.home.defaultSize);
    expect(settings.data[SettingBoxKey.recommendCardWidth], 240);
  });

  testWidgets('density icon edits the active home layout only after save', (
    tester,
  ) async {
    final controller = _Controller();
    await _pumpToolbar(tester, controller);
    await tester.tap(find.byTooltip('Display density'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('studio-canvas-home')), findsOneWidget);
    await tester.drag(
      find.byKey(const ValueKey('studio-size')),
      const Offset(36, 0),
    );
    await tester.pumpAndSettle();
    expect(DesktopFeedLayout.instance.value, 240);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    StudioLayout.attach(settings);
    expect(DesktopFeedLayout.instance.value, greaterThan(240));
    expect(settings.data[DesktopFeedLayout.preferenceKey], isNull);
    expect(settings.data[SettingBoxKey.recommendCardWidth], 240);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.scrollController.dispose();
  });

  testWidgets('history actions follow availability and loading state', (
    tester,
  ) async {
    final controller = _Controller();
    await _pumpToolbar(tester, controller);
    await tester.pumpAndSettle();
    final back = find.byType(DesktopBackButton);
    expect(tester.getSize(back), const Size(32, 36));
    expect(
      find.descendant(of: back, matching: find.byIcon(Icons.chevron_left)),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Previous recommendations'));
    expect(controller.previousCount, 0);

    controller.desktopCanGoBack.value = true;
    controller.desktopCanGoForward.value = true;
    await tester.pump();
    await tester.tap(find.byTooltip('Previous recommendations'));
    await tester.tap(find.byTooltip('Next recommendations'));
    expect(controller.previousCount, 1);
    expect(controller.nextCount, 1);

    final rotation = find.descendant(
      of: find.byType(DesktopFeedToolbar),
      matching: find.byType(RotationTransition),
    );
    controller.desktopLoading.value = true;
    await tester.pump();
    expect(rotation, findsNothing);
    await tester.tap(find.byTooltip('Refresh'));
    expect(controller.refreshCount, 0);

    controller.desktopRefreshing.value = true;
    await tester.pump();
    final turns = tester.widget<RotationTransition>(rotation).turns;
    final initialTurn = turns.value;
    await tester.pump(const Duration(milliseconds: 200));
    expect(turns.value, isNot(initialTurn));

    controller.desktopRefreshing.value = false;
    controller.desktopLoading.value = false;
    await tester.pump();
    await tester.tap(find.byTooltip('Refresh'));
    expect(controller.refreshCount, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.scrollController.dispose();
  });

  test('return viewport maps the first visible card after density changes', () {
    final wide = DesktopFeedGeometry(
      width: 1230,
      cardWidth: 240,
      textScaler: TextScaler.noScaling,
    );
    final narrow = DesktopFeedGeometry(
      width: 740,
      cardWidth: 255,
      textScaler: TextScaler.noScaling,
    );
    final oldOffset = (wide.itemExtent + DesktopFeedLayout.spacing) * 2.5;
    final index = wide.firstItemAt(oldOffset);
    final newOffset = narrow.offsetForItem(
      index,
      previousGeometry: wide,
      previousOffset: oldOffset,
    );
    final newStride = narrow.itemExtent + DesktopFeedLayout.spacing;
    expect(newOffset / newStride, closeTo(index ~/ narrow.columns + 0.5, 0.01));
  });

  testWidgets('compact controls keep history and density reachable', (
    tester,
  ) async {
    final controller = _Controller();
    controller.desktopCanGoBack.value = true;
    await _pumpToolbar(tester, controller, compact: true);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(DesktopFeedToolbar)).width, 32);
    await tester.tap(find.byIcon(Icons.tune));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Previous recommendations'));
    await tester.pumpAndSettle();
    expect(controller.previousCount, 1);

    await tester.tap(find.byIcon(Icons.tune));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Display density'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('studio-canvas-home')), findsOneWidget);
    await tester.drag(
      find.byKey(const ValueKey('studio-size')),
      const Offset(36, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(DesktopFeedLayout.instance.value, 240);
    expect(settings.data[StudioLayout.storageKey], isNull);
    expect(settings.data[DesktopFeedLayout.preferenceKey], isNull);
    expect(settings.data[SettingBoxKey.recommendCardWidth], 240);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.scrollController.dispose();
  });

  test('desktop density adapts from a minimum window to a wide display', () {
    final small = DesktopFeedGeometry(
      width: 496,
      cardWidth: DesktopFeedDensity.comfortable.cardWidth,
      textScaler: TextScaler.noScaling,
    );
    final normal = DesktopFeedGeometry(
      width: 1366,
      cardWidth: DesktopFeedDensity.comfortable.cardWidth,
      textScaler: TextScaler.noScaling,
    );
    final dense = DesktopFeedGeometry(
      width: 1366,
      cardWidth: DesktopFeedDensity.dense.cardWidth,
      textScaler: TextScaler.noScaling,
    );
    expect(small.columns, greaterThanOrEqualTo(1));
    expect(normal.columns, greaterThan(small.columns));
    expect(dense.columns, greaterThan(normal.columns));
    expect(dense.itemExtent, lessThan(normal.itemExtent));

    final largeText = DesktopFeedGeometry(
      width: 496,
      cardWidth: DesktopFeedDensity.comfortable.cardWidth,
      textScaler: const TextScaler.linear(2),
    );
    expect(largeText.columns, small.columns);
    expect(largeText.itemExtent - small.itemExtent, 90);
  });
}
