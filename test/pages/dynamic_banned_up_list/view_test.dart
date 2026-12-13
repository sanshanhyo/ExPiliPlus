import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/dynamic_banned_up_list/view.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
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
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(ThemeData theme) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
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
    expect(
      Theme.of(tester.element(find.byType(ListTile))).brightness,
      Brightness.dark,
    );
    expect(find.text('UID：1001'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
