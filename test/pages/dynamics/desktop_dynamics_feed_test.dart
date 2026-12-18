import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart'
    as custom_refresh;
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/dynamics/result.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/desktop_dynamic_video.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/desktop_dynamics_feed.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/dynamic_panel.dart';
import 'package:ex_piliplus/pages/dynamics_tab/controller.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryBox implements Box<dynamic> {
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EmptyAccountBox implements Box<LoginAccount> {
  @override
  bool get isNotEmpty => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _postJson(String id, String type) => {
  'id_str': id,
  'type': type,
  'modules': {
    'module_author': {
      'mid': 100,
      'name': '记录生活的作者$id',
      'face': '',
      'type': 'AUTHOR_TYPE_NORMAL',
      'pub_time': '3分钟前',
    },
    'module_dynamic': {
      'desc': {'text': '这是动态正文$id'},
      if (type == 'DYNAMIC_TYPE_AV')
        'major': {
          'type': 'MAJOR_TYPE_ARCHIVE',
          'archive': {
            'bvid': 'BV17x411w7KC',
            'cover': '',
            'title': '关注作者的视频标题',
            'duration_text': '03:12',
            'stat': {'play': '2.3万', 'danmaku': '126'},
          },
        },
    },
    'module_stat': {
      'forward': {'count': 1},
      'comment': {'count': 12},
      'like': {'count': 123, 'status': false},
    },
  },
};

DynamicItemModel _post(String id, String type) =>
    DynamicItemModel.fromJson(_postJson(id, type));

class _FeedController extends GetxController implements DynamicsTabController {
  _FeedController(List<DynamicItemModel> items, {this.isEnd = true})
    : loadingState = Rx(Success<List<DynamicItemModel>?>(items));

  @override
  final Rx<LoadingState<List<DynamicItemModel>?>> loadingState;
  @override
  final ScrollController scrollController = ScrollController();
  @override
  final refreshKey = GlobalKey<custom_refresh.RefreshIndicatorState>();
  @override
  bool isLoading = false;
  @override
  bool isEnd;
  int loads = 0;

  @override
  Future<void> onLoadMore() async {
    loads++;
    isEnd = true;
    loadingState.value.dataOrNull?.add(_post('new', 'DYNAMIC_TYPE_WORD'));
    loadingState.refresh();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double scale = 1,
}) async {
  await tester.pumpWidget(
    GetMaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
        ),
        child: child!,
      ),
      home: Scaffold(body: child),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    Accounts.account = _EmptyAccountBox();
    GStorage.setting = _MemoryBox();
    GStorage.localCache = _MemoryBox();
  });
  setUp(() => Get.testMode = true);
  tearDown(Get.reset);

  test('columns keep posts readable as width and text size change', () {
    expect(desktopDynamicsColumnCount(300), 1);
    expect(desktopDynamicsColumnCount(736), 2);
    expect(desktopDynamicsColumnCount(1140), 3);
    expect(desktopDynamicsColumnCount(1140, textScale: 1.4), 2);
    expect(desktopDynamicsColumnCount(2600), 4);
  });

  test('formatted dynamic durations are converted for progress previews', () {
    expect(desktopDynamicVideoDuration('03:12'), 192);
    expect(desktopDynamicVideoDuration('1:02:03'), 3723);
    expect(desktopDynamicVideoDuration(''), 0);
    expect(desktopDynamicVideoDuration(null), 0);
    expect(desktopDynamicVideoDuration('直播中'), 0);
    expect(desktopDynamicVideoDuration('-1:00'), 0);
  });

  testWidgets('video posts keep text and actions with a 16:9 cover', (
    tester,
  ) async {
    await _pump(
      tester,
      Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 360,
          child: DynamicPanel(
            desktopFeed: true,
            item: _post('video', 'DYNAMIC_TYPE_AV'),
          ),
        ),
      ),
      scale: 1.5,
    );
    expect(find.text('关注作者的视频标题'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('123'), findsOneWidget);
    expect(find.byType(DesktopDynamicVideo), findsOneWidget);
    final cover = tester.getSize(
      find.descendant(
        of: find.byType(DesktopDynamicVideo),
        matching: find.byType(NetworkImgLayer),
      ),
    );
    expect(cover.width / cover.height, closeTo(16 / 9, 0.001));
    final coverRect = tester.getRect(find.byType(DesktopDynamicVideo));
    final durationRect = tester.getRect(find.text('03:12'));
    expect(coverRect.right - durationRect.right, closeTo(9, 0.01));
    expect(coverRect.bottom - durationRect.bottom, closeTo(7, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('forward posts retain original text and video content', (
    tester,
  ) async {
    final json = _postJson('forward', 'DYNAMIC_TYPE_FORWARD');
    json['orig'] = _postJson('original', 'DYNAMIC_TYPE_AV');
    await _pump(
      tester,
      SingleChildScrollView(
        child: SizedBox(
          width: 360,
          child: DynamicPanel(
            desktopFeed: true,
            item: DynamicItemModel.fromJson(json),
          ),
        ),
      ),
    );
    expect(find.text('关注作者的视频标题'), findsOneWidget);
    expect(find.textContaining('@记录生活的作者original'), findsOneWidget);
    expect(find.byType(DesktopDynamicVideo), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mixed feed preserves server order and fills a short viewport', (
    tester,
  ) async {
    final controller = _FeedController([
      _post('first', 'DYNAMIC_TYPE_WORD'),
      _post('second', 'DYNAMIC_TYPE_AV'),
    ], isEnd: false);
    addTearDown(controller.scrollController.dispose);
    await _pump(tester, DesktopDynamicsFeed(controller: controller));
    expect(controller.loads, 1);
    final cards = tester.widgetList<DynamicPanel>(find.byType(DynamicPanel));
    expect(cards.map((card) => card.item.idStr), ['first', 'second', 'new']);
    expect(tester.takeException(), isNull);
  });
}
