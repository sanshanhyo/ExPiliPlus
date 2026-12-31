import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/video_card/video_card_h.dart';
import 'package:yuri/models/model_hot_video_item.dart';
import 'package:yuri/common/widgets/video_card/studio_video_template.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/models/model_rec_video_item.dart';
import 'package:yuri/models_new/video/video_shot/data.dart';
import 'package:yuri/pages/rcmd/widgets/desktop_feed_layout.dart';
import 'package:yuri/pages/rcmd/widgets/desktop_video_card.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/pages/rcmd/widgets/desktop_video_preview.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/accounts/account.dart';
import 'package:yuri/utils/storage.dart';
import 'package:flutter/gestures.dart';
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

RcmdVideoItemModel _video({
  int duration = 0,
  String ownerName = '记录生活的小王',
  String? avatar,
}) => RcmdVideoItemModel.fromJson({
  'id': 170001,
  'bvid': 'BV17x411w7KC',
  'cid': 279786,
  'goto': 'av',
  'pic': '',
  'title': '这是一个桌面推荐流里的长标题，用来验证紧凑布局与大字号下的显示效果',
  'duration': duration,
  'pubdate': 1700000000,
  'owner': {'mid': 1001, 'name': ownerName, 'face': avatar},
  'stat': {'view': 1260000, 'danmaku': 1260},
  'is_followed': 1,
  'rcmd_reason': {'content': '这是服务器返回的一条比较长的推荐理由'},
});

Future<void> _pumpCard(
  WidgetTester tester, {
  required double width,
  required double textScale,
  RcmdVideoItemModel? video,
  bool listLayout = false,
}) async {
  tester.view.physicalSize = const Size(900, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    GetMaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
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
            height: listLayout
                ? null
                : DesktopFeedGeometry(
                    studio: StudioLayout.current,
                    width: width,
                    cardWidth: width,
                    textScaler: TextScaler.linear(textScale),
                  ).itemExtent,
            child: DesktopVideoCard(
              listLayout: listLayout,
              videoItem: video ?? _video(),
            ),
          ),
        ),
      ),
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

  testWidgets(
    'title size alone preserves the original uploader avatar and header',
    (tester) async {
      StudioLayout.attach(GStorage.setting);
      addTearDown(() => StudioLayout.attach(GStorage.setting));
      final video = _video(avatar: 'https://example.invalid/avatar.jpg');
      for (final scale in [.85, 1.0, 1.6, 2.0]) {
        await const StudioLayout().withSize(StudioArea.card, 18).save();
        await _pumpCard(tester, width: 170, textScale: scale, video: video);
        final image = find.byWidgetPredicate(
          (w) =>
              w is NetworkImgLayer &&
              w.src == 'https://example.invalid/avatar.jpg',
        );
        expect(tester.getSize(image), const Size(30, 30));
        expect(
          tester.getTopLeft(image).dx,
          lessThan(tester.getTopLeft(find.text(video.title)).dx),
        );
        expect(tester.widget<Text>(find.text(video.title)).style?.fontSize, 18);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'live compact templates move the cover and metadata without removing actions',
    (tester) async {
      StudioLayout.attach(GStorage.setting);
      addTearDown(() => StudioLayout.attach(GStorage.setting));
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: StudioCardScope(
            child: Builder(
              builder: (context) {
                final template = StudioVideoTemplate.of(context);
                return Material(
                  child: Center(
                    child: SizedBox(
                      width: 300,
                      height: 68,
                      child: Row(
                        children: [
                          ...template.pair(
                            const SizedBox(width: 88, child: Text('cover')),
                            Expanded(
                              child: template.metadata(
                                context,
                                title: const Text('video'),
                                author: 'owner',
                                date: 'date',
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => taps++,
                            icon: const Icon(Icons.more_horiz),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      expect(
        tester.getCenter(find.text('cover')).dx,
        lessThan(tester.getCenter(find.text('video')).dx),
      );
      await const StudioLayout().withItems(StudioArea.card, [
        'date',
        'title',
        'cover',
      ]).save();
      await tester.pumpAndSettle();
      expect(find.text('owner'), findsNothing);
      expect(
        tester.getCenter(find.text('cover')).dx,
        greaterThan(tester.getCenter(find.text('video')).dx),
      );
      expect(
        tester.getCenter(find.text('date')).dy,
        lessThan(tester.getCenter(find.text('video')).dy),
      );
      await tester.tap(find.byIcon(Icons.more_horiz));
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'hot and ranked video templates reorder without breaking card taps',
    (tester) async {
      StudioLayout.attach(GStorage.setting);
      addTearDown(() => StudioLayout.attach(GStorage.setting));
      final item = HotVideoItemModel.fromJson({
        'aid': 170001,
        'bvid': 'BV17x411w7KC',
        'cid': 279786,
        'pic': '',
        'title': '热门投稿',
        'duration': 314,
        'pubdate': 1700000000,
        'owner': {'mid': 1001, 'name': '视频作者'},
        'stat': {'view': 125000, 'danmaku': 324},
      });
      var taps = 0;
      await const StudioLayout()
          .withItems(.card, ['stats', 'title', 'cover'])
          .withSize(.card, 18)
          .save();
      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 360,
                height: 100,
                child: VideoCardH(videoItem: item, onTap: () => taps++),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('视频作者'), findsNothing);
      expect(
        tester.getCenter(find.byType(NetworkImgLayer)).dx,
        greaterThan(tester.getCenter(find.text('热门投稿')).dx),
      );
      expect(
        tester.getCenter(find.byKey(const ValueKey('studio-meta-stats'))).dy,
        lessThan(tester.getCenter(find.text('热门投稿')).dy),
      );
      await tester.tap(find.text('热门投稿'));
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('custom metadata follows the saved order and fits large text', (
    tester,
  ) async {
    StudioLayout.attach(GStorage.setting);
    addTearDown(() => StudioLayout.attach(GStorage.setting));
    await const StudioLayout()
        .withItems(StudioArea.card, [
          'title',
          'cover',
          'stats',
          'author',
          'date',
        ])
        .withSize(StudioArea.card, 18)
        .save();
    for (final scale in [0.85, 1.0, 1.6, 2.0]) {
      await _pumpCard(
        tester,
        width: 168,
        textScale: scale,
        video: _video(
          duration: 247,
          avatar: 'https://example.invalid/avatar.jpg',
        ),
      );
      final ids = ['title', 'cover', 'stats', 'author', 'date'];
      final rows = ids
          .map((id) => tester.getRect(find.byKey(ValueKey('card-$id'))))
          .toList();
      for (var i = 1; i < rows.length; i++) {
        expect(rows[i].top, greaterThan(rows[i - 1].bottom));
      }
      expect(
        tester.widget<Text>(find.textContaining('这是一个桌面')).style?.fontSize,
        18,
      );
      expect(find.text('04:07'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('cover-only card collapses metadata without losing the menu', (
    tester,
  ) async {
    StudioLayout.attach(GStorage.setting);
    addTearDown(() => StudioLayout.attach(GStorage.setting));
    await const StudioLayout().withItems(StudioArea.card, ['cover']).save();
    await _pumpCard(tester, width: 202, textScale: 1);
    expect(find.textContaining('记录生活'), findsNothing);
    expect(find.textContaining('这是一个桌面'), findsNothing);
    expect(
      tester.getSize(find.byType(DesktopVideoCard)).height,
      closeTo(202 / Style.aspectRatio16x9, .01),
    );
    await tester.tapAt(const Offset(40, 50), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text('复制链接'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (width, scale) in [(180.0, 1.0), (240.0, 1.3), (190.0, 2.0)]) {
    testWidgets('desktop card fits $width wide at $scale text scale', (
      tester,
    ) async {
      await _pumpCard(tester, width: width, textScale: scale);
      expect(tester.takeException(), isNull);
      expect(find.byType(Card), findsNothing);
      final cover = tester.getSize(find.byType(NetworkImgLayer).first);
      expect(cover.width / cover.height, closeTo(16 / 9, 0.001));
      expect(find.textContaining('记录生活的小王'), findsOneWidget);
      expect(find.textContaining('已关注'), findsOneWidget);
    });
  }

  testWidgets('narrow result lists stack the cover above the title', (
    tester,
  ) async {
    await _pumpCard(tester, width: 220, textScale: 1.2, listLayout: true);
    expect(tester.takeException(), isNull);
    final image = tester.widget<NetworkImgLayer>(
      find.byType(NetworkImgLayer).first,
    );
    expect(image.width, 220);
    expect(image.sourceAspectRatio, Style.aspectRatio16x9);
    expect(image.desktopMotion, isTrue);
  });

  testWidgets('hover actions keep watch later without the browser button', (
    tester,
  ) async {
    await _pumpCard(tester, width: 260, textScale: 1);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(800, 800));
    await mouse.moveTo(tester.getCenter(find.byType(DesktopVideoCard)));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.open_in_new), findsNothing);
    expect(find.byTooltip('在浏览器中打开 鼠标中键'), findsNothing);
    expect(find.byTooltip('添加到稍后再看'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await mouse.removePointer();
  });

  testWidgets('recommendation badge follows uploader on the same row', (
    tester,
  ) async {
    await _pumpCard(tester, width: 260, textScale: 1);
    final owner = find.text('记录生活的小王');
    final reason = find.textContaining('服务器返回');
    final ownerRect = tester.getRect(owner);
    final reasonRect = tester.getRect(reason);
    expect(reasonRect.center.dy, closeTo(ownerRect.center.dy, 0.1));
    expect(reasonRect.left - ownerRect.right, closeTo(11, 0.1));
    final decoration =
        tester
                .widget<DecoratedBox>(
                  find
                      .ancestor(of: reason, matching: find.byType(DecoratedBox))
                      .first,
                )
                .decoration
            as BoxDecoration;
    final reasonText = tester.widget<Text>(reason);
    expect(decoration.color, const Color(0xFF46363B));
    expect(reasonText.style?.color, const Color(0xFFFFE2E9));
    expect(tester.takeException(), isNull);
  });

  testWidgets('long uploader and badge fit with avatar and large text', (
    tester,
  ) async {
    const longName = '这是一个非常长的用户名用来验证头像旁的空间';
    await _pumpCard(
      tester,
      width: 190,
      textScale: 2,
      video: _video(
        ownerName: longName,
        avatar: 'https://example.invalid/avatar.jpg',
      ),
    );
    expect(find.text(longName), findsOneWidget);
    expect(find.textContaining('服务器返回'), findsOneWidget);
    expect(find.byType(NetworkImgLayer), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('right click opens the existing video action menu', (
    tester,
  ) async {
    await _pumpCard(tester, width: 260, textScale: 1);
    const pointer = Offset(37, 84);
    await tester.tapAt(pointer, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text('BV17x411w7KC'), findsOneWidget);
    expect(find.text('复制链接'), findsOneWidget);
    final first = tester.getRect(find.text('复制链接'));
    expect(first.left - pointer.dx, inInclusiveRange(0, 70));
    expect(first.top - pointer.dy, inInclusiveRange(0, 38));
    expect(find.text('不感兴趣'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test(
    'hover timestamp displays whole seconds at fractional pointer positions',
    () {
      expect(desktopPreviewTimestamp(0.5, 1819), '15:09');
      expect(desktopPreviewTimestamp(0, 1819), '00:00');
      expect(desktopPreviewTimestamp(1, 1819), '30:19');
      expect(desktopPreviewTimestamp(2, 1819), '30:19');
    },
  );

  test(
    'progress thumbnails map timestamps across sprite boundaries safely',
    () {
      final data = VideoShotData(
        imgXLen: 2,
        imgYLen: 2,
        imgXSize: 160,
        imgYSize: 90,
        image: ['first.jpg', 'second.jpg'],
        index: [0, 0, 10, 20, 30, 40, 50, 60, 70],
      );
      expect(desktopPreviewFrameIndex(data, 0, 70), 0);
      expect(desktopPreviewFrameIndex(data, 0.5, 70), 3);
      expect(desktopPreviewFrameIndex(data, 40 / 70, 70), 4);
      expect(desktopPreviewFrameIndex(data, 1, 70), 7);
      expect(desktopPreviewFrameIndex(data, 2, 70), 7);
      expect(desktopPreviewFrameIndex(data, -1, 70), 0);
    },
  );
}
