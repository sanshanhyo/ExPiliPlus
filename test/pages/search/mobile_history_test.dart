import 'dart:typed_data';

import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/search/controller.dart';
import 'package:ex_piliplus/pages/search/widgets/mobile_history.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _TestSearch extends SSearchController {
  _TestSearch() : super('history');
  String? selected;

  @override
  void onClickKeyword(String keyword, {bool clearSuggest = true}) =>
      selected = keyword;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _TestSearch search;
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('pin-settings', bytes: Uint8List(0));
    GStorage.historyWord = await Hive.openBox(
      'pin-history',
      bytes: Uint8List(0),
    );
    await GStorage.setting.putAll({
      SettingBoxKey.enableHotKey: false,
      SettingBoxKey.enableSearchRcmd: false,
      SettingBoxKey.searchSuggestion: false,
    });
  });
  setUp(() async {
    Get.testMode = true;
    await GStorage.historyWord.clear();
    search = Get.put(_TestSearch());
  });
  tearDown(Get.reset);
  tearDownAll(Hive.close);

  test(
    'local pins survive reopening without reordering legacy exports',
    () async {
      await search.replaceHistory([
        'topic A',
        'topic B',
        'topic B',
        ' ',
        'topic C',
      ]);
      await search.togglePin('topic C');
      Get.reset();
      search = Get.put(_TestSearch());
      expect(search.orderedHistory, ['topic C', 'topic A', 'topic B']);
      expect(search.historyList, ['topic A', 'topic B', 'topic C']);
      expect(search.matchingHistory('TOP', limit: 2), ['topic C', 'topic A']);
      search.recordSearchHistory.value = false;
      expect(search.matchingHistory('TOP'), isEmpty);
      await search.togglePin('topic C');
      expect(search.orderedHistory, search.historyList);
    },
  );

  test('import, removal and clear do not resurrect old pins', () async {
    await search.replaceHistory(['red', 'green', 'blue']);
    await search.togglePin('green');
    await search.togglePin('blue');
    await search.replaceHistory(['red', 'green']);
    await search.removeHistory({'green'});
    await search.replaceHistory(['red', 'green', 'blue']);
    expect(search.pinnedHistory, isEmpty);
    await search.togglePin('blue');
    await search.replaceHistory([]);
    expect(GStorage.historyWord.isEmpty, isTrue);
  });

  testWidgets(
    'narrow preview, expansion, pin, select, batch and single deletion',
    (tester) async {
      final terms = List.generate(12, (i) => 'term number $i');
      await tester.runAsync(() => search.replaceHistory(terms));
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
              child: SizedBox(
                width: 300,
                child: CustomScrollView(
                  slivers: [MobileHistorySection(search: search)],
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text(terms.last), findsNothing);
      search.recordSearchHistory.value = false;
      await tester.pumpAndSettle();
      expect(find.text(terms.first), findsNothing);
      search.recordSearchHistory.value = true;
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.expand_more));
      await tester.pumpAndSettle();
      await tester.tap(find.text(terms[1]));
      expect(search.selected, terms[1]);
      await tester.longPress(find.text(terms.first));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pin'));
      await tester.pumpAndSettle();
      expect(search.isPinned(terms.first), isTrue);
      await tester.tap(find.byIcon(Icons.checklist_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text(terms.first));
      await tester.tap(find.text(terms[1]));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.delete_outline_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(search.pinnedHistory, isEmpty);
      expect(search.orderedHistory, terms.skip(2));
      await tester.longPress(find.text(terms[2]));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(search.orderedHistory, terms.skip(3));
      await tester.tap(find.byIcon(Icons.expand_less));
      await tester.pumpAndSettle();
      expect(find.text(terms.last), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
