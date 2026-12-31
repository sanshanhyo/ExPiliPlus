import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/common/widgets/video_card/video_card_v.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/models/common/stat_type.dart';
import 'package:yuri/models/model_rec_video_item.dart';
import 'package:yuri/utils/date_utils.dart';
import 'package:yuri/utils/storage.dart';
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

RcmdVideoItemModel _video({
  String goto = 'av',
  String? reason = '百万播放',
  bool followed = true,
}) => RcmdVideoItemModel.fromJson({
  'id': 170001,
  'bvid': 'BV17x411w7KC',
  'cid': 279786,
  'goto': goto,
  'pic': '',
  'title': '在家做一顿好吃的晚饭',
  'duration': 540,
  'pubdate': 1700000000,
  'owner': {'mid': 1001, 'name': '记录生活的小王'},
  'stat': {'view': 1260000, 'danmaku': 1260},
  'is_followed': followed ? 1 : 0,
  'rcmd_reason': {'content': reason},
});

Future<void> _pumpCard(
  WidgetTester tester, {
  required RcmdVideoItemModel video,
  double screenWidth = 320,
  double textScale = 1.3,
  double? cardWidth,
  TextStyle? bodyStyle,
}) async {
  tester.view.physicalSize = Size(screenWidth, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  // Match the default two-column recommendation grid and its scaled text area.
  final width =
      cardWidth ?? (screenWidth - 2 * Style.safeSpace - Style.cardSpace) / 2;
  await tester.pumpWidget(
    GetMaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(
        cardTheme: const CardThemeData(margin: EdgeInsets.zero),
        textTheme: bodyStyle == null ? null : TextTheme(bodyMedium: bodyStyle),
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            height: width / Style.aspectRatio + 90 * textScale,
            child: VideoCardV(videoItem: video),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    GStorage.setting = _MemoryBox();
    GStorage.localCache = _MemoryBox();
  });

  setUp(() => Get.testMode = true);
  tearDown(Get.reset);

  testWidgets(
    'mobile grid respects a split layout and keeps the interactive thumbnail',
    (tester) async {
      final store = GStorage.setting;
      StudioLayout.attach(store, mobile: true);
      addTearDown(() => StudioLayout.attach(store, mobile: false));
      final layout = const StudioLayout()
          .withItems(.card, ['author', 'cover', 'title'])
          .withSize(.card, 17);
      await layout.save();
      final video = _video();
      await _pumpCard(tester, video: video);
      final cover = tester.getRect(find.byType(NetworkImgLayer));
      expect(tester.getCenter(find.text('记录生活的小王')).dy, lessThan(cover.top));
      expect(
        tester.getCenter(find.text(video.title)).dy,
        greaterThan(cover.bottom),
      );
      expect(tester.widget<Text>(find.text(video.title)).style?.fontSize, 17);
      expect(find.byIcon(StatType.play.iconData), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('four-column cards fit both default and moved caption groups', (
    tester,
  ) async {
    StudioLayout.attach(GStorage.setting, mobile: true);
    addTearDown(() => StudioLayout.attach(GStorage.setting, mobile: false));
    for (final layout in [
      const StudioLayout(),
      const StudioLayout()
          .withItems(.card, ['author', 'cover', 'date', 'stats', 'title'])
          .withSize(.card, 18),
    ]) {
      await layout.save();
      for (final width in [72.0, 85.0]) {
        await _pumpCard(tester, video: _video(), cardWidth: width);
        expect(find.text('记录生活的小王'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets(
    'default narrow grid keeps uploader and following status visible',
    (
      tester,
    ) async {
      await _pumpCard(tester, video: _video());

      expect(tester.takeException(), isNull);
      expect(find.text('已关注'), findsOneWidget);
      expect(find.text('百万播放'), findsNothing);
      final owner = find.text('记录生活的小王');
      expect(owner, findsOneWidget);
      expect(tester.getSize(owner).width, greaterThanOrEqualTo(12 * 1.3 * 3));
      expect(find.byIcon(StatType.play.iconData), findsOneWidget);
      expect(find.byIcon(StatType.danmaku.iconData), findsOneWidget);
    },
  );

  testWidgets('wide card preserves recommendation, following and video stats', (
    tester,
  ) async {
    final video = _video();
    await _pumpCard(
      tester,
      video: video,
      screenWidth: 700,
      cardWidth: 320,
      textScale: 1,
    );

    expect(tester.takeException(), isNull);
    expect(find.text('百万播放'), findsOneWidget);
    expect(find.text('已关注'), findsOneWidget);
    expect(find.text('记录生活的小王'), findsOneWidget);
    expect(find.byIcon(StatType.play.iconData), findsOneWidget);
    expect(find.byIcon(StatType.danmaku.iconData), findsOneWidget);
    expect(
      find.text(
        DateFormatUtils.dateFormat(
          video.pubdate,
          short: VideoCardV.shortFormat,
          long: VideoCardV.longFormat,
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('normal phone card retains both badges and all recent stats', (
    tester,
  ) async {
    final video = _video()
      ..pubdate = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    await _pumpCard(
      tester,
      video: video,
      screenWidth: 390,
      textScale: 1,
    );

    expect(tester.takeException(), isNull);
    expect(find.text('百万播放'), findsOneWidget);
    expect(find.text('已关注'), findsOneWidget);
    expect(find.text('记录生活的小王'), findsOneWidget);
    expect(find.byIcon(StatType.play.iconData), findsOneWidget);
    expect(find.byIcon(StatType.danmaku.iconData), findsOneWidget);
    expect(find.text('刚刚'), findsOneWidget);
  });

  testWidgets('long recommendation cannot push uploader out with large text', (
    tester,
  ) async {
    const reason = '这是一个长度很长但可能由服务端返回的推荐理由';
    await _pumpCard(
      tester,
      video: _video(reason: reason),
      textScale: 2,
      bodyStyle: const TextStyle(letterSpacing: 1.5),
    );

    expect(tester.takeException(), isNull);
    expect(find.text(reason), findsNothing);
    expect(find.text('记录生活的小王'), findsOneWidget);
    expect(find.byIcon(StatType.play.iconData), findsOneWidget);
    expect(find.byIcon(StatType.danmaku.iconData), findsNothing);
  });

  testWidgets('picture keeps content type and omits danmaku', (tester) async {
    await _pumpCard(
      tester,
      video: _video(goto: 'picture', followed: false),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('动态'), findsOneWidget);
    expect(find.text('记录生活的小王'), findsOneWidget);
    expect(find.byIcon(StatType.play.iconData), findsOneWidget);
    expect(find.byIcon(StatType.danmaku.iconData), findsNothing);
  });

  testWidgets('bangumi type has priority over long recommendation', (
    tester,
  ) async {
    final video = _video(
      goto: 'bangumi',
      reason: '大家都在看的精彩番剧推荐',
      followed: false,
    )..pgcBadge = '独家';
    await _pumpCard(tester, video: video);

    expect(tester.takeException(), isNull);
    expect(find.text('独家'), findsOneWidget);
    expect(find.text('大家都在看的精彩番剧推荐'), findsNothing);
    expect(find.text('记录生活的小王'), findsOneWidget);
  });
}
