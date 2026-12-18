import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/search/search_type.dart';
import 'package:ex_piliplus/models/search/result.dart';
import 'package:ex_piliplus/pages/home/widgets/desktop_search_bar.dart';
import 'package:ex_piliplus/pages/rcmd/widgets/desktop_video_card.dart';
import 'package:ex_piliplus/pages/search_panel/video/controller.dart';
import 'package:ex_piliplus/pages/search_panel/video/desktop_results.dart';
import 'package:ex_piliplus/pages/search_panel/view.dart';
import 'package:ex_piliplus/pages/search_result/desktop_view.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Box<T> implements Box<T> {
  @override
  T? get(dynamic key, {T? defaultValue}) => defaultValue;

  @override
  bool get isNotEmpty => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

typedef _PageId = (String, SearchType);

class _Metrics {
  final firstPages = <_PageId>{};
  final nextPages = <_PageId>[];
  final layouts = <_PageId>{};
}

class _Controller extends SearchVideoController {
  _Controller(_Fixture panel)
    : metrics = panel.metrics,
      super(
        keyword: panel.keyword,
        searchType: panel.searchType,
        tag: panel.tag,
        desktop: true,
      );

  final _Metrics metrics;

  @override
  Future<LoadingState<SearchVideoData>> customGetData() async {
    final id = (keyword, searchType);
    if (page > 1) {
      metrics.nextPages.add(id);
      return Success(SearchVideoData(list: []));
    }
    metrics.firstPages.add(id);
    return Success(
      SearchVideoData(
        numResults: 20,
        list: List.generate(
          20,
          (i) => SearchVideoItemModel.fromJson({
            'type': 'video',
            'aid': 170001 + i,
            'bvid': 'BV17x411w7KC',
            'pic': '',
            'title': '$keyword <em class="keyword">result</em> $i',
            'description': 'Offline fixture',
            'duration': '00:00',
            'pubdate': 1700000000,
            'mid': 1001,
            'author': 'Test uploader',
            'play': 100,
            'danmaku': 10,
          }),
        ),
      ),
    );
  }
}

// Real page, controller lifecycle, scroll layout and video pagination. Supply
// offline responses and lightweight contents for the five non-video tabs.
class _Fixture extends CommonSearchPanel {
  const _Fixture({
    required super.keyword,
    required super.searchType,
    required super.tag,
    required this.metrics,
  });
  final _Metrics metrics;
  @override
  State<_Fixture> createState() => _FixtureState();
}

class _FixtureState
    extends
        CommonSearchPanelState<
          _Fixture,
          SearchVideoData,
          SearchVideoItemModel
        > {
  @override
  late final _Controller controller;

  @override
  void initState() {
    super.initState();
    controller = registerController(() => _Controller(widget));
  }

  @override
  Widget get buildLoading => const SliverToBoxAdapter();

  @override
  Widget buildList(List<SearchVideoItemModel> list) => SliverLayoutBuilder(
    builder: (context, constraints) {
      widget.metrics.layouts.add((widget.keyword, widget.searchType));
      return switch (widget.searchType) {
        .all || .video => DesktopSearchVideoResults(
          items: list,
          onLoadMore: controller.onLoadMore,
        ),
        _ => const SliverToBoxAdapter(child: SizedBox(height: 1200)),
      };
    },
  );
}

void main() {
  setUpAll(() {
    GStorage.setting = _Box<dynamic>();
    GStorage.localCache = _Box<dynamic>();
    Accounts.account = _Box<LoginAccount>();
    // Card menus initialise guest device information on first access.
    Request();
    Request.dio.interceptors
      ..clear()
      ..add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(
              Response<dynamic>(
                requestOptions: options,
                statusCode: 200,
                data: const {
                  'code': 0,
                  'data': {'b_3': 'offline', 'b_4': 'offline'},
                },
              ),
            );
          },
        ),
      );
  });

  testWidgets(
    'resizing a full desktop history paginates only visible results',
    (tester) async {
      Get.testMode = true;
      addTearDown(Get.reset);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final metrics = _Metrics();
      await tester.binding.setSurfaceSize(const Size(1320, 370));
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DesktopSearchResultPage(
            keyword: 'query0',
            initialCategory: SearchType.all,
            panelBuilder: (category, keyword, tag, {required desktop}) =>
                _Fixture(
                  keyword: keyword,
                  searchType: category,
                  tag: tag,
                  metrics: metrics,
                ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (var i = 0; i < 8; i++) {
        if (i != 0) {
          final search = tester.widget<DesktopSearchBar>(
            find.byType(DesktopSearchBar),
          );
          await search.onSearch!('query$i');
          await tester.pumpAndSettle();
        }
        for (final category in SearchType.desktopActives) {
          final tab = find.descendant(
            of: find.byType(TabBar),
            matching: find.byKey(ValueKey(category)),
          );
          await tester.ensureVisible(tab);
          await tester.tap(tab.hitTestable());
          await tester.pumpAndSettle();
        }
      }

      final videoTab = find.descendant(
        of: find.byType(TabBar),
        matching: find.byKey(const ValueKey(SearchType.video)),
      );
      await tester.ensureVisible(videoTab);
      await tester.tap(videoTab.hitTestable());
      await tester.pumpAndSettle();
      expect(
        tester.widget<_Fixture>(find.byType(_Fixture)).searchType,
        SearchType.video,
      );
      expect(
        metrics.firstPages,
        hasLength(8 * SearchType.desktopActives.length),
      );
      expect(
        metrics.nextPages,
        isEmpty,
        reason: 'The initial viewport must not reach the last item.',
      );
      metrics.layouts.clear();
      await tester.binding.setSurfaceSize(const Size(1800, 1100));
      await tester.pumpAndSettle();
      const active = ('query7', SearchType.video);
      final mounted = find.byType(_Fixture, skipOffstage: false).evaluate();
      final grids = find
          .byType(DesktopSearchVideoResults, skipOffstage: false)
          .evaluate();
      final cards = find
          .byType(DesktopVideoCard, skipOffstage: false)
          .evaluate();
      final background = metrics.nextPages.where((id) => id != active).length;
      final counters = {
        'visited': metrics.firstPages.length,
        'mounted_panels': mounted.length,
        'mounted_grids': grids.length,
        'mounted_cards': cards.length,
        'panels_laid_out_on_resize': metrics.layouts.length,
        'background_next_pages': background,
        'visible_next_pages': metrics.nextPages.length - background,
      };
      debugPrint('DESKTOP_SEARCH_HISTORY ${jsonEncode(counters)}');
      expect(metrics.layouts, {active});
      expect(mounted.length, lessThanOrEqualTo(8));
      expect(cards.length, inInclusiveRange(1, 20));
      expect(metrics.nextPages, [active]);
      expect(grids, hasLength(1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
}
