import 'dart:async';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/models/common/account_type.dart';
import 'package:yuri/models/search/suggest.dart';
import 'package:yuri/models_new/search/search_trending/list.dart';
import 'package:yuri/pages/home/widgets/desktop_search_bar.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/accounts/account.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryBox implements Box<dynamic> {
  final data = <dynamic, dynamic>{};
  int writes = 0;

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => data[key] ?? defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async {
    writes++;
    data[key] = value is List ? List<dynamic>.from(value) : value;
  }

  @override
  Future<void> delete(dynamic key) async {
    data.remove(key);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pumpSearch(
  WidgetTester tester, {
  Widget search = const DesktopSearchBar(),
}) async {
  await tester.pumpWidget(
    GetMaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      getPages: [
        GetPage(
          name: '/searchResult',
          page: () => Scaffold(
            body: Text('result ${Get.parameters['keyword']}'),
          ),
        ),
      ],
      home: Scaffold(
        body: Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(width: 160, child: search),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

SearchSuggestItem _suggestion(String term, {String? label}) =>
    SearchSuggestItem.fromJson({'term': term, 'name': label ?? term});

void main() {
  final settings = _MemoryBox();
  final history = _MemoryBox();
  final initialAccounts = List<Account>.of(Accounts.accountMode);

  setUpAll(() {
    GStorage.setting = settings;
    GStorage.historyWord = history;
  });

  setUp(() {
    Get.testMode = true;
    settings.data
      ..clear()
      ..addAll({
        SettingBoxKey.enableHotKey: false,
        SettingBoxKey.searchSuggestion: false,
      });
    history.data.clear();
    history.writes = 0;
  });

  tearDown(() {
    Get.reset();
    Accounts.accountMode.setAll(0, initialAccounts);
  });

  testWidgets('Enter opens results and moves a saved query to the front once', (
    tester,
  ) async {
    history.data['cacheList'] = ['second', 'first'];
    await _pumpSearch(tester);
    await tester.enterText(find.byType(TextField), 'first');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.text('result first'), findsOneWidget);
    expect(history.data['cacheList'], ['first', 'second']);
    expect(history.writes, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a slow submission does not block a different query', (
    tester,
  ) async {
    final pending = Completer<void>();
    final submitted = <String>[];
    await _pumpSearch(
      tester,
      search: DesktopSearchBar(
        onSearch: (word) async {
          submitted.add(word);
          if (word == 'first') await pending.future;
        },
      ),
    );
    await tester.tap(find.byIcon(Icons.search_outlined));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
    for (final word in ['first', 'second']) {
      await tester.enterText(find.byType(TextField), word);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
    }
    expect(submitted, ['first', 'second']);
    pending.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('search icon submits the default query with history disabled', (
    tester,
  ) async {
    settings.data[SettingBoxKey.recordSearchHistory] = false;
    await _pumpSearch(
      tester,
      search: const DesktopSearchBar(hintText: 'default query'),
    );
    await tester.tap(find.byIcon(Icons.search_outlined));
    await tester.pumpAndSettle();

    expect(find.text('result default query'), findsOneWidget);
    expect(history.writes, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'empty search anchors history and trending, and Escape dismisses',
    (
      tester,
    ) async {
      settings.data[SettingBoxKey.enableHotKey] = true;
      history.data['cacheList'] = ['recent query'];
      await _pumpSearch(
        tester,
        search: DesktopSearchBar(
          loadTrending: () async => [
            SearchTrendingItemModel(keyword: 'on air', showName: 'On air'),
          ],
        ),
      );

      await tester.tap(find.byIcon(Icons.history));
      await tester.pumpAndSettle();
      final recent = find.text('recent query');
      final trending = find.text('On air');
      final field = find.byType(TextField);
      expect(recent, findsOneWidget);
      expect(trending, findsOneWidget);
      expect(
        tester.getTopLeft(recent).dy,
        greaterThan(tester.getBottomLeft(field).dy),
      );
      expect(
        tester.getTopRight(trending).dx,
        lessThanOrEqualTo(tester.getTopRight(field).dx),
      );

      expect(DesktopSearchBar.handleEscape(), KeyEventResult.handled);
      await tester.pumpAndSettle();
      expect(recent, findsNothing);
      expect(trending, findsNothing);
      expect(field, findsOneWidget);
      expect(DesktopSearchBar.handleEscape(), isNull);

      await tester.tap(field);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(20, 400));
      await tester.pumpAndSettle();
      expect(recent, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('history can be cleared from the floating list', (tester) async {
    history.data['cacheList'] = ['last query'];
    await _pumpSearch(tester);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    final confirm = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(TextButton, 'Clear'),
    );
    expect(confirm, findsOneWidget);
    await tester.tap(confirm);
    await tester.pumpAndSettle();

    expect(history.data['cacheList'], isNull);
    expect(find.text('last query'), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'typing is debounced, ignores stale suggestions and arrows submit a choice',
    (tester) async {
      settings.data[SettingBoxKey.searchSuggestion] = true;
      final requests = <String, Completer<List<SearchSuggestItem>>>{};
      final queries = <String>[];
      await _pumpSearch(
        tester,
        search: DesktopSearchBar(
          loadSuggestions: (term) =>
              (requests[term] = Completer<List<SearchSuggestItem>>()).future,
          onSearch: (query) async => queries.add(query),
        ),
      );

      final field = find.byType(TextField);
      await tester.enterText(field, 'old');
      await tester.pump(const Duration(milliseconds: 210));
      expect(requests, isEmpty);
      await tester.pump(const Duration(milliseconds: 10));
      expect(requests.keys, ['old']);

      await tester.enterText(field, 'new');
      await tester.pump(const Duration(milliseconds: 220));
      expect(requests.keys, ['old', 'new']);

      requests['new']!.complete([
        _suggestion('new one', label: '<em>new</em> one'),
        _suggestion('new two', label: '<em>new</em> two'),
      ]);
      await tester.pumpAndSettle();
      requests['old']!.complete([_suggestion('stale')]);
      await tester.pumpAndSettle();
      expect(find.text('stale', findRichText: true), findsNothing);
      expect(find.text('new two', findRichText: true), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(queries, ['new two']);
      expect(history.data['cacheList'], ['new two']);
      expect(history.writes, 1);
      expect(find.text('result new two'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a signed-in incognito session hides and never writes history', (
    tester,
  ) async {
    final signedIn = LoginAccount(DefaultCookieJar(), null, null);
    Accounts.accountMode[AccountType.main.index] = signedIn;
    Accounts.accountMode[AccountType.recommend.index] = signedIn;
    Accounts.accountMode[AccountType.heartbeat.index] = AnonymousAccount();
    history.data['cacheList'] = ['previous query'];
    final queries = <String>[];

    await _pumpSearch(
      tester,
      search: DesktopSearchBar(onSearch: (query) async => queries.add(query)),
    );
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(find.text('previous query'), findsNothing);
    expect(Accounts.anonymousSearchAccount, same(Accounts.heartbeat));

    await tester.enterText(find.byType(TextField), 'private query');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(queries, ['private query']);
    expect(history.data['cacheList'], ['previous query']);
    expect(history.writes, 0);
  });

  testWidgets('recognized Bilibili links retain their route handling', (
    tester,
  ) async {
    await _pumpSearch(tester);
    await tester.enterText(
      find.byType(TextField),
      'bilibili://search?keyword=linked',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.text('result linked'), findsOneWidget);
    expect(history.data['cacheList'], isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'keyword restores in place and external search nodes stay owned',
    (
      tester,
    ) async {
      final controller = TextEditingController();
      final focus = FocusNode();
      final keyword = ValueNotifier('Original query');
      await _pumpSearch(
        tester,
        search: ValueListenableBuilder(
          valueListenable: keyword,
          builder: (context, value, _) => DesktopSearchBar(
            controller: controller,
            focusNode: focus,
            keyword: value,
          ),
        ),
      );
      expect(controller.text, 'Original query');
      focus.requestFocus();
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Unsubmitted');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isFalse);
      expect(controller.text, 'Unsubmitted');

      keyword.value = 'Restored query';
      await tester.pumpAndSettle();
      expect(controller.text, 'Restored query');

      await tester.pumpWidget(const SizedBox.shrink());
      controller.text = 'still owned by parent';
      expect(controller.text, 'still owned by parent');
      controller.dispose();
      focus.dispose();
      keyword.dispose();
      expect(tester.takeException(), isNull);
    },
  );
}
