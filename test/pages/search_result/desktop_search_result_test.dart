import 'dart:io' show Platform;

import 'package:yuri/common/widgets/back_detector.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/models/common/search/search_type.dart';
import 'package:yuri/pages/home/widgets/desktop_search_bar.dart';
import 'package:yuri/pages/search_result/controller.dart';
import 'package:yuri/pages/search_result/desktop_view.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryBox implements Box<dynamic> {
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      key == SettingBoxKey.enableHotKey ? false : defaultValue;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ResultFixture extends StatefulWidget {
  const _ResultFixture({
    required this.keyword,
    required this.category,
  });

  final String keyword;
  final SearchType category;

  @override
  State<_ResultFixture> createState() => _ResultFixtureState();
}

class _ResultFixtureState extends State<_ResultFixture> {
  final _scroll = ScrollController();
  var _filtered = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TextButton(
        onPressed: () => setState(() => _filtered = !_filtered),
        child: Text(_filtered ? 'filtered' : 'unfiltered'),
      ),
      Expanded(
        child: ListView.builder(
          key: ValueKey((widget.keyword, widget.category)),
          controller: _scroll,
          itemExtent: 40,
          itemCount: 80,
          itemBuilder: (_, index) => Text('${widget.keyword} result $index'),
        ),
      ),
    ],
  );
}

Future<void> _pumpSearch(
  WidgetTester tester, {
  Map<String, String>? tags,
  VoidCallback? onBack,
  String initialKeyword = 'first',
  SearchType category = SearchType.all,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: BackDetector(
        onBack: onBack ?? () {},
        child: DesktopSearchResultPage(
          keyword: initialKeyword,
          initialCategory: category,
          panelBuilder: (category, keyword, tag, {required desktop}) {
            expect(desktop, isTrue);
            tags?[keyword] = tag;
            return _ResultFixture(keyword: keyword, category: category);
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _submitSearch(WidgetTester tester, String keyword) async {
  final bar = tester.widget<DesktopSearchBar>(find.byType(DesktopSearchBar));
  await bar.onSearch!(keyword);
  await tester.pumpAndSettle();
}

Finder _categoryTab(SearchType category) => find.descendant(
  of: find.byType(TabBar),
  matching: find.byKey(ValueKey(category)),
);

Future<void> _mouseHistory(WidgetTester tester, int button) async {
  const location = Offset(48, 100);
  final pointer = await tester.createGesture(
    kind: PointerDeviceKind.mouse,
    buttons: button,
  );
  await pointer.addPointer(location: location);
  await pointer.down(location);
  await pointer.up();
  await pointer.removePointer();
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    GStorage.setting = _MemoryBox();
    GStorage.historyWord = _MemoryBox();
  });

  setUp(() => Get.testMode = true);
  tearDown(() {
    BackDetector.desktopNavigationHandler = null;
    Get.reset();
  });

  testWidgets(
    'empty desktop search focuses the field without an empty request',
    (tester) async {
      final tags = <String, String>{};
      await _pumpSearch(tester, tags: tags, initialKeyword: '');
      expect(tags, isEmpty);
      expect(
        tester
            .widget<DesktopSearchBar>(find.byType(DesktopSearchBar))
            .focusNode!
            .hasFocus,
        isTrue,
      );
      await _submitSearch(tester, 'actual query');
      expect(tags.keys, ['actual query']);
      expect(find.text('actual query result 0'), findsOneWidget);
    },
  );

  testWidgets('refresh and Home target the visible query and category', (
    tester,
  ) async {
    final tags = <String, String>{};
    await _pumpSearch(tester, tags: tags);
    await _submitSearch(tester, 'second');
    await tester.tap(_categoryTab(SearchType.video));
    await tester.pumpAndSettle();

    final previous = Get.find<SearchResultController>(tag: tags['first']);
    final active = Get.find<SearchResultController>(tag: tags['second']);
    final modifier = Platform.isMacOS
        ? LogicalKeyboardKey.metaLeft
        : LogicalKeyboardKey.controlLeft;
    await tester.sendKeyDownEvent(modifier);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.sendKeyUpEvent(modifier);
    await tester.sendKeyEvent(LogicalKeyboardKey.home);

    expect(active.refreshIndex.value, SearchType.video.index);
    expect(active.toTopIndex.value, SearchType.video.index);
    expect(previous.refreshIndex.value, -1);
    expect(previous.toTopIndex.value, -1);
  });

  testWidgets(
    'side buttons restore keyword, category, filter and scroll position',
    (tester) async {
      var appBack = 0;
      var homeHistory = 0;
      BackDetector.desktopNavigationHandler = (_) {
        homeHistory++;
        return false;
      };
      await _pumpSearch(tester, onBack: () => appBack++);
      await tester.tap(_categoryTab(SearchType.video));
      await tester.pumpAndSettle();
      expect(tester.widget<TabBar>(find.byType(TabBar)).controller?.index, 1);
      await tester.tap(find.text('unfiltered').hitTestable());
      final firstList = find.byKey(const ValueKey(('first', SearchType.video)));
      await tester.drag(firstList, const Offset(0, -260));
      await tester.pumpAndSettle();
      final previousOffset = tester
          .widget<ListView>(firstList)
          .controller!
          .offset;
      expect(previousOffset, greaterThan(0));

      await _submitSearch(tester, 'second');
      expect(
        find.byKey(const ValueKey(('second', SearchType.video))).hitTestable(),
        findsOneWidget,
      );
      expect(find.text('unfiltered').hitTestable(), findsOneWidget);
      await tester.tap(_categoryTab(SearchType.media_bangumi));
      await tester.pumpAndSettle();

      await _mouseHistory(tester, kBackMouseButton);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'first',
      );
      expect(find.text('filtered').hitTestable(), findsOneWidget);
      expect(firstList.hitTestable(), findsOneWidget);
      expect(
        tester.widget<ListView>(firstList).controller!.offset,
        previousOffset,
      );

      await _mouseHistory(tester, kForwardMouseButton);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'second',
      );
      expect(
        find
            .byKey(const ValueKey(('second', SearchType.media_bangumi)))
            .hitTestable(),
        findsOneWidget,
      );
      expect(homeHistory, 0);
      expect(appBack, 0);

      await _mouseHistory(tester, kBackMouseButton);
      await _mouseHistory(tester, kBackMouseButton);
      expect(homeHistory, 1);
      expect(appBack, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('new searches prune forward history and release old queries', (
    tester,
  ) async {
    final tags = <String, String>{};
    await _pumpSearch(tester, tags: tags);

    for (var i = 2; i <= 9; i++) {
      await _submitSearch(tester, 'query $i');
      if (i == 2) {
        await tester.tap(find.text('unfiltered').hitTestable());
        await tester.pumpAndSettle();
      }
    }
    expect(
      Get.isRegistered<SearchResultController>(tag: tags['first']),
      isFalse,
    );
    expect(
      Get.isRegistered<SearchResultController>(tag: tags['query 2']),
      isTrue,
      reason: 'Mounted queries: $tags',
    );

    await tester.tap(find.byKey(const Key('desktop-search-back')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'query 8',
    );
    await _submitSearch(tester, 'other');
    expect(
      Get.isRegistered<SearchResultController>(tag: tags['query 9']),
      isFalse,
    );
    expect(
      tester
          .widget<IconButton>(
            find.byKey(const Key('desktop-search-forward')),
          )
          .onPressed,
      isNull,
    );

    for (var i = 0; i < 7; i++) {
      await _mouseHistory(tester, kBackMouseButton);
    }
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'query 2',
    );
    expect(find.text('filtered').hitTestable(), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(
      tags.values.any(
        (tag) => Get.isRegistered<SearchResultController>(tag: tag),
      ),
      isFalse,
    );
  });

  testWidgets('compact header keeps an editable field and video category', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(480, 400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _pumpSearch(tester, category: SearchType.video);
    final field = tester.getRect(find.byType(TextField));
    expect(field.right, lessThan(480));
    expect(field.width, greaterThan(110));
    expect(
      _categoryTab(SearchType.video).hitTestable(),
      findsOneWidget,
    );
    final tabBar = tester.widget<TabBar>(find.byType(TabBar));
    final scroll = tabBar.scrollController!.position;
    await tester.sendEventToBinding(
      PointerScrollEvent(
        kind: PointerDeviceKind.mouse,
        scrollDelta: Offset(0, scroll.maxScrollExtent),
        position: tester.getCenter(find.byType(TabBar)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(_categoryTab(SearchType.article).hitTestable());
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey(('first', SearchType.article))).hitTestable(),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
