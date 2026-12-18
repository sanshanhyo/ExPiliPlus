import 'dart:async';

import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/search/video_search_type.dart';
import 'package:ex_piliplus/models/search/result.dart';
import 'package:ex_piliplus/pages/rcmd/widgets/desktop_feed_layout.dart';
import 'package:ex_piliplus/pages/rcmd/widgets/desktop_video_card.dart';
import 'package:ex_piliplus/pages/search_panel/video/controller.dart';
import 'package:ex_piliplus/pages/search_panel/video/desktop_filters.dart';
import 'package:ex_piliplus/pages/search_panel/video/desktop_preferences.dart';
import 'package:ex_piliplus/pages/search_panel/video/desktop_results.dart';
import 'package:ex_piliplus/pages/search_panel/video/desktop_toolbar.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Settings implements Box<dynamic> {
  final stored = <dynamic, dynamic>{};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      stored[key] ?? defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async => stored[key] = value;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _GuestAccounts implements Box<LoginAccount> {
  @override
  bool get isNotEmpty => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SearchController extends SearchVideoController {
  _SearchController()
    : super(
        keyword: 'Graphics',
        searchType: .video,
        tag: 'test',
        desktop: true,
      );

  final pages = <int>[];
  final requests =
      <({String order, int? begin, int? end, int? duration, int? zone})>[];
  Completer<LoadingState<SearchVideoData>>? pendingPage;

  @override
  Future<LoadingState<SearchVideoData>> customGetData() {
    pages.add(page);
    requests.add((
      order: order,
      begin: pubBegin,
      end: pubEnd,
      duration: videoDurationType?.index,
      zone: videoZoneType?.tids,
    ));
    final pending = pendingPage;
    pendingPage = null;
    return pending?.future ?? Future.value(Success(SearchVideoData(list: [])));
  }
}

SearchVideoItemModel _video() => SearchVideoItemModel.fromJson({
  'type': 'video',
  'aid': 170001,
  'bvid': 'BV17x411w7KC',
  'pic': '',
  'title': 'Guide to <em class="keyword">graphics cards</em>',
  'description': 'A practical video description.',
  'duration': '00:00',
  'pubdate': 1700000000,
  'mid': 1001,
  'author': 'Test uploader',
  'play': 1260000,
  'danmaku': 1260,
});

Widget _app(Widget body) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: body),
);

void main() {
  final settings = _Settings();

  setUpAll(() {
    GStorage.setting = settings;
    GStorage.localCache = _Settings();
    Accounts.account = _GuestAccounts();
  });

  test('publication filters use inclusive local dates', () {
    final date = DateTime(2026, 12, 13, 9);
    expect(const DesktopSearchFilters().queryRange(date), (null, null));
    const week = DesktopSearchFilters(time: .week);
    final (begin, end) = week.queryRange(date);
    expect(begin, DateTime(2026, 12, 7).millisecondsSinceEpoch ~/ 1000);
    expect(
      end,
      DateTime(2026, 12, 13, 23, 59, 59).millisecondsSinceEpoch ~/ 1000,
    );
    final custom = DesktopSearchFilters(
      time: .custom,
      range: (start: DateTime(2026, 10, 18), end: DateTime(2026, 11, 1)),
    );
    expect(
      custom.queryRange(date).$1,
      DateTime(2026, 10, 18).millisecondsSinceEpoch ~/ 1000,
    );
    expect(custom.copyWith(time: .all).range, isNull);
  });

  testWidgets('keyboard reload during page two queues a real first page', (
    tester,
  ) async {
    final controller = _SearchController();
    addTearDown(controller.onClose);
    final first = Completer<LoadingState<SearchVideoData>>();
    controller
      ..pendingPage = first
      ..onInit();
    first.complete(Success(SearchVideoData(list: [_video()])));
    await tester.pump();
    final second = Completer<LoadingState<SearchVideoData>>();
    controller.pendingPage = second;
    final loading = controller.onLoadMore();
    final reload = controller.onReload();
    final duplicateReload = controller.onReload();
    expect(controller.loadingState.value, isA<Success>());
    expect(controller.pages, [1, 2]);
    second.complete(Success(SearchVideoData(list: [_video()])));
    await Future.wait([loading, reload, duplicateReload]);
    expect(controller.pages, [1, 2, 1]);
    expect(controller.loadingState.value, isA<Success>());
    expect(controller.loadingState.value.data, isEmpty);
    expect(controller.isLoading, isFalse);
  });

  testWidgets(
    'sort and filter apply after an active request using latest selections',
    (tester) async {
      final controller = _SearchController();
      final inFlight = Completer<LoadingState<SearchVideoData>>();
      controller
        ..pendingPage = inFlight
        ..onInit();
      final order = controller.selectDesktopOrder(.pubdate);
      final filters = controller.applyDesktopFilters(
        const DesktopSearchFilters(duration: .tenMins, zone: .knowledge),
      );
      expect(controller.requests.length, 1);
      inFlight.complete(Success(SearchVideoData(list: [])));
      await Future.wait([order, filters]);
      expect(controller.requests, [
        (order: '', begin: null, end: null, duration: 0, zone: null),
        (order: 'pubdate', begin: null, end: null, duration: 1, zone: 36),
      ]);
      controller.onClose();
    },
  );

  testWidgets(
    'filter popover fits a short window and removes one condition at a time',
    (tester) async {
      tester.view.physicalSize = const Size(460, 330);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = _SearchController()..onInit();

      await tester.pumpWidget(
        _app(
          Align(
            alignment: Alignment.topCenter,
            child: DesktopSearchToolbar(controller: controller),
          ),
        ),
      );
      final popup = find.byKey(const ValueKey('desktop-search-filter-popup'));
      final l10n = AppLocalizations.of(
        tester.element(find.byType(DesktopSearchToolbar)),
      );
      await tester.tap(find.byTooltip(l10n.searchFilter));
      await tester.pumpAndSettle();
      expect(popup, findsOneWidget);
      final bounds = tester.getRect(popup);
      expect(bounds.left, greaterThanOrEqualTo(8));
      expect(bounds.bottom, lessThanOrEqualTo(322));

      await tester.tap(find.widgetWithText(ChoiceChip, l10n.searchLastWeek));
      final duration = find.widgetWithText(
        ChoiceChip,
        l10n.searchDurationUnderTen,
      );
      await tester.ensureVisible(duration);
      await tester.pump();
      await tester.tap(duration);
      await tester.tap(find.widgetWithText(FilledButton, l10n.commonConfirm));
      await tester.pumpAndSettle();

      expect(
        controller.desktopFilters.value.time,
        DesktopSearchPublicationTime.week,
      );
      expect(
        controller.desktopFilters.value.duration,
        VideoDurationType.tenMins,
      );
      final timeChip = find.widgetWithText(InputChip, l10n.searchLastWeek);
      final delete = find.descendant(
        of: timeChip,
        matching: find.byIcon(Icons.close),
      );
      await tester.tap(delete);
      await tester.pumpAndSettle();
      expect(
        controller.desktopFilters.value.time,
        DesktopSearchPublicationTime.all,
      );
      expect(
        controller.desktopFilters.value.duration,
        VideoDurationType.tenMins,
      );
      expect(
        find.widgetWithText(InputChip, l10n.searchDurationUnderTen),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      controller.onClose();
    },
  );

  testWidgets(
    'search cards highlight matches and switch to a descriptive list',
    (tester) async {
      final preferences = DesktopSearchPreferences.instance;
      addTearDown(() {
        preferences
          ..selectLayout(false)
          ..selectDensity(.standard);
      });
      final item = _video();
      await tester.pumpWidget(
        _app(
          CustomScrollView(
            slivers: [
              DesktopSearchVideoResults(items: [item]),
            ],
          ),
        ),
      );
      final titleFinder = find.text('Guide to graphics cards');
      final title = tester.widget<Text>(titleFinder);
      final spans = (title.textSpan! as TextSpan).children!.cast<TextSpan>();
      expect(spans[1].text, 'graphics cards');
      expect(spans[1].style?.color, isNotNull);
      expect(find.text('A practical video description.'), findsNothing);
      expect(
        tester
            .widget<DesktopVideoCard>(find.byType(DesktopVideoCard))
            .listLayout,
        isFalse,
      );

      preferences
        ..selectLayout(true)
        ..selectDensity(DesktopFeedDensity.dense);
      await tester.pumpAndSettle();
      expect(find.text('A practical video description.'), findsOneWidget);
      expect(
        tester
            .widget<DesktopVideoCard>(find.byType(DesktopVideoCard))
            .listLayout,
        isTrue,
      );
      expect(settings.stored['desktopSearchListLayout'], true);
      expect(settings.stored['desktopSearchCardDensity'], 'dense');
      expect(settings.stored['desktopRecommendCardWidth'], isNull);
      expect(tester.takeException(), isNull);
    },
  );
}
