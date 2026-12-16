import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/dynamic_banned_up_list/view.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryBox implements Box<dynamic> {
  final Map<dynamic, dynamic> entries = {};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      entries.containsKey(key) ? entries[key] : defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async {
    entries[key] = value;
  }

  @override
  Future<void> putAll(Map<dynamic, dynamic> entries) async {
    this.entries.addAll(entries);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(ThemeData theme) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  navigatorObservers: [FlutterSmartDialog.observer],
  builder: FlutterSmartDialog.init(),
  theme: theme,
  home: const DynamicBannedUpListPage(),
);

void main() {
  final cache = _MemoryBox();

  setUpAll(() {
    GStorage.setting = _MemoryBox();
    GStorage.localCache = cache;
  });

  setUp(cache.entries.clear);

  testWidgets('empty state follows application theme changes', (tester) async {
    for (final brightness in Brightness.values) {
      final theme = ThemeData(
        fontFamily: 'App Test Font',
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.orange,
          brightness: brightness,
        ).copyWith(outline: Colors.purple),
      );
      await tester.pumpWidget(_app(theme));
      await tester.pumpAndSettle();

      expect(find.byType(Scaffold), findsOneWidget);
      expect(find.byType(AppBar), findsOneWidget);
      expect(find.byTooltip('添加 UP'), findsOneWidget);
      final emptyText = find.text('名单中暂无 UP');
      expect(emptyText, findsOneWidget);
      expect(
        tester.widget<Text>(emptyText).style?.color,
        theme.colorScheme.outline,
      );
      expect(
        Theme.of(tester.element(emptyText)).brightness,
        brightness,
      );
      expect(
        DefaultTextStyle.of(tester.element(emptyText)).style.fontFamily,
        'App Test Font',
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('legacy blocked IDs use application themed list controls', (
    tester,
  ) async {
    await cache.put(LocalCacheKey.dynamicBannedMids, {1001});
    final theme = ThemeData.dark();

    await tester.pumpWidget(_app(theme));
    await tester.pumpAndSettle();

    expect(find.byType(Scaffold), findsOneWidget);
    expect(find.byType(ListTile), findsOneWidget);
    expect(find.byType(TextButton), findsOneWidget);
    expect(find.byTooltip('添加 UP'), findsOneWidget);
    expect(
      Theme.of(tester.element(find.byType(ListTile))).brightness,
      Brightness.dark,
    );
    expect(find.text('UID：1001'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('add action validates UID and persists a new blocked uploader', (
    tester,
  ) async {
    await tester.pumpWidget(_app(ThemeData.dark()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('添加 UP'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.enterText(find.byType(TextField), '0');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('请输入有效的正整数 UID'), findsOneWidget);
    expect(Pref.dynamicBannedMids, isEmpty);

    await tester.enterText(find.byType(TextField), '2002');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('UID：2002'), findsOneWidget);
    expect(find.text('动态屏蔽 UP 名单（1）'), findsOneWidget);
    expect(Pref.dynamicBannedMids, {2002});
    expect(Pref.dynamicBannedUps.single.mid, 2002);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_app(ThemeData.light()));
    await tester.pumpAndSettle();
    expect(find.text('UID：2002'), findsOneWidget);
    expect(find.byTooltip('添加 UP'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancel and duplicate additions preserve blocked uploader data', (
    tester,
  ) async {
    await Pref.setDynamicAuthorPermanentlyBlocked(
      1001,
      true,
      name: '已有 UP',
    );
    await tester.pumpWidget(_app(ThemeData.light()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('添加 UP'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '2002');
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(Pref.dynamicBannedMids, {1001});

    await tester.tap(find.byTooltip('添加 UP'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '1001');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('该 UP 主已在动态屏蔽名单中'), findsOneWidget);
    expect(Pref.dynamicBannedUps.single.name, '已有 UP');
    expect(Pref.dynamicBannedMids, {1001});
    expect(find.byType(ListTile), findsOneWidget);

    final dismiss = SmartDialog.dismiss(status: SmartStatus.allToast);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await dismiss;
    expect(tester.takeException(), isNull);
  });
}
