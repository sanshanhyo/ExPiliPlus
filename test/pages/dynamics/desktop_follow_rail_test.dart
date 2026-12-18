import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/dynamics/up.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/desktop_author_hover_card.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/desktop_follow_rail.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryBox implements Box<dynamic> {
  final stored = <dynamic, dynamic>{};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      stored[key] ?? defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async {
    stored[key] = value;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

FollowUpModel _data({int authorCount = 2}) => FollowUpModel.fromJson({
  'up_list': {
    'items': List.generate(
      authorCount,
      (index) => {
        'mid': index + 1,
        'uname': '最近更新的作者${index + 1}',
        'face': '',
        'has_update': true,
      },
    ),
    'has_more': false,
  },
  'live_users': {
    'count': 1,
    'items': [
      {
        'mid': 99,
        'uname': '正在直播的作者',
        'face': '',
        'room_id': 1234,
      },
    ],
  },
});

Future<void> _pumpRail(
  WidgetTester tester, {
  FollowUpModel? data,
  ValueChanged<int>? onSelectUp,
  ValueChanged<LiveUserItem>? onOpenLive,
  VoidCallback? onLoadMore,
  bool forceCollapsed = false,
  bool reduceMotion = false,
  double scale = 1,
  int accountMid = 10,
}) => tester.pumpWidget(
  MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: appLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
        disableAnimations: reduceMotion,
      ),
      child: child!,
    ),
    home: Scaffold(
      body: Row(
        children: [
          DesktopFollowRail(
            data: data ?? _data(),
            selectedMid: -1,
            onSelectUp: onSelectUp ?? (_) {},
            onOpenLive: onOpenLive ?? (_) {},
            onLoadMore: onLoadMore,
            forceCollapsed: forceCollapsed,
            accountMid: accountMid,
          ),
          const Expanded(child: SizedBox()),
        ],
      ),
    ),
  ),
);

void main() {
  final settings = _MemoryBox();
  setUpAll(() => GStorage.setting = settings);
  setUp(settings.stored.clear);

  testWidgets('author selection clears unread and live keeps its own action', (
    tester,
  ) async {
    final data = _data();
    final selected = <int>[];
    LiveUserItem? openedLive;
    await _pumpRail(
      tester,
      data: data,
      onSelectUp: selected.add,
      onOpenLive: (item) => openedLive = item,
    );
    expect(find.text('我的动态'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('最近更新的作者1'));
    expect(selected, [1]);
    expect(data.upList!.first.hasUpdate, isFalse);
    await tester.tap(find.text('全部动态'));
    expect(selected, [1, -1]);
    await tester.tap(find.text('正在直播的作者'));
    expect(openedLive?.roomId, 1234);
    expect(selected, [1, -1]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('collapsed choice persists after recreating the rail', (
    tester,
  ) async {
    await _pumpRail(tester);
    expect(
      tester.getSize(find.byType(DesktopFollowRail)).width,
      DesktopFollowRail.expandedWidth,
    );
    await tester.tap(find.byTooltip('收起关注列表'));
    await tester.pump();
    expect(
      settings.stored[DesktopFollowRail.collapsedSettingKey],
      isTrue,
    );
    await tester.pump(DesktopMotion.exit ~/ 2);
    expect(
      tester.getSize(find.byType(DesktopFollowRail)).width,
      allOf(
        greaterThan(DesktopFollowRail.collapsedWidth),
        lessThan(DesktopFollowRail.expandedWidth),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byType(DesktopFollowRail)).width,
      DesktopFollowRail.collapsedWidth,
    );
    await tester.pumpWidget(const SizedBox());
    await _pumpRail(tester);
    expect(
      tester.getSize(find.byType(DesktopFollowRail)).width,
      DesktopFollowRail.collapsedWidth,
    );
    await tester.tap(find.byTooltip('展开关注列表'));
    await tester.pumpAndSettle();
    expect(
      settings.stored[DesktopFollowRail.collapsedSettingKey],
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow window collapses without replacing the saved choice', (
    tester,
  ) async {
    await _pumpRail(tester, forceCollapsed: true, scale: 2);
    expect(
      tester.getSize(find.byType(DesktopFollowRail)).width,
      DesktopFollowRail.collapsedWidth,
    );
    expect(
      settings.stored.containsKey(DesktopFollowRail.collapsedSettingKey),
      isFalse,
    );
    await _pumpRail(tester, scale: 2);
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byType(DesktopFollowRail)).width,
      DesktopFollowRail.expandedWidth,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion collapses the rail in one frame', (tester) async {
    await _pumpRail(tester, reduceMotion: true);
    await tester.tap(find.byTooltip('收起关注列表'));
    await tester.pump();
    expect(
      tester.getSize(find.byType(DesktopFollowRail)).width,
      DesktopFollowRail.collapsedWidth,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('an empty first page fills the viewport without scrolling', (
    tester,
  ) async {
    var requests = 0;
    final data = _data(authorCount: 0);
    await _pumpRail(tester, data: data, onLoadMore: () => requests++);
    expect(requests, 1);
    for (var i = 0; i < 5; i++) {
      await _pumpRail(tester, data: data, onLoadMore: () => requests++);
    }
    expect(requests, 3, reason: 'duplicate or filtered pages are bounded');
    await tester.tap(find.byKey(const ValueKey('follow-rail-continue')));
    expect(requests, 4);
  });

  testWidgets('scrolling near the end requests more authors', (tester) async {
    var loadCount = 0;
    await _pumpRail(
      tester,
      data: _data(authorCount: 30),
      onLoadMore: () => loadCount++,
    );
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(loadCount, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('right click pins and unpins without opening the author feed', (
    tester,
  ) async {
    final selected = <int>[];
    await _pumpRail(tester, onSelectUp: selected.add);
    final author = find.text('最近更新的作者1');
    await tester.tap(
      author,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('置顶'));
    await tester.pumpAndSettle();
    final storageKey = DesktopFollowRail.pinnedSettingKey(10);
    expect(settings.stored[storageKey], [
      {'mid': 1, 'uname': '最近更新的作者1', 'face': ''},
    ]);
    expect(author, findsOneWidget);
    expect(selected, isEmpty);
    expect(
      tester.getTopLeft(author).dy,
      lessThan(tester.getTopLeft(find.text('直播中')).dy),
    );

    await tester.tap(
      author,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消置顶'));
    await tester.pumpAndSettle();
    expect(settings.stored[storageKey], isEmpty);
    expect(selected, isEmpty);
    expect(
      tester.getTopLeft(author).dy,
      greaterThan(tester.getTopLeft(find.text('直播中')).dy),
    );
  });

  testWidgets('pinned authors survive absent data and account changes', (
    tester,
  ) async {
    final storageKey = DesktopFollowRail.pinnedSettingKey(10);
    settings.stored[storageKey] = [
      {'mid': 150, 'uname': '置顶但未载入的作者', 'face': ''},
    ];
    final selected = <int>[];
    await _pumpRail(tester, onSelectUp: selected.add, forceCollapsed: true);
    final pinnedAvatar = find.byWidgetPredicate(
      (widget) => widget is DesktopAuthorHoverCard && widget.mid == 150,
    );
    expect(pinnedAvatar, findsOneWidget);
    await tester.tap(pinnedAvatar);
    expect(selected, [150]);

    await _pumpRail(tester, accountMid: 11, forceCollapsed: true);
    expect(pinnedAvatar, findsNothing);
    await _pumpRail(tester);
    expect(find.text('置顶但未载入的作者'), findsOneWidget);
  });

  testWidgets('dragging a pinned author persists the new order', (
    tester,
  ) async {
    final storageKey = DesktopFollowRail.pinnedSettingKey(10);
    settings.stored[storageKey] = [
      {'mid': 1, 'uname': '作者一', 'face': ''},
      {'mid': 2, 'uname': '作者二', 'face': ''},
    ];
    await _pumpRail(tester);
    final dragHandle = find.byIcon(Icons.drag_indicator).first;
    final gesture = await tester.startGesture(
      tester.getCenter(dragHandle),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(kPressTimeout);
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump(const Duration(milliseconds: 250));
    await gesture.up();
    await tester.pumpAndSettle();

    final pins = settings.stored[storageKey] as List;
    expect(pins.map((item) => item['mid']), [2, 1]);
    expect(
      tester.getTopLeft(find.text('最近更新的作者2')).dy,
      lessThan(tester.getTopLeft(find.text('最近更新的作者1')).dy),
    );
  });

  testWidgets('holding a pinned avatar can reorder the collapsed rail', (
    tester,
  ) async {
    final storageKey = DesktopFollowRail.pinnedSettingKey(10);
    settings.stored[storageKey] = [
      {'mid': 1, 'uname': '作者一', 'face': ''},
      {'mid': 2, 'uname': '作者二', 'face': ''},
    ];
    final selected = <int>[];
    await _pumpRail(tester, forceCollapsed: true, onSelectUp: selected.add);
    final avatar = find.byWidgetPredicate(
      (widget) => widget is DesktopAuthorHoverCard && widget.mid == 1,
    );
    final gesture = await tester.startGesture(
      tester.getCenter(avatar),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(kLongPressTimeout);
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump(const Duration(milliseconds: 250));
    await gesture.up();
    await tester.pumpAndSettle();

    final pins = settings.stored[storageKey] as List;
    expect(pins.map((item) => item['mid']), [2, 1]);
    expect(selected, isEmpty);
  });
}
