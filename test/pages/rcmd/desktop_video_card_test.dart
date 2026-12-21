import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/model_rec_video_item.dart';
import 'package:ex_piliplus/models_new/video/video_shot/data.dart';
import 'package:ex_piliplus/pages/rcmd/widgets/desktop_video_card.dart';
import 'package:ex_piliplus/pages/rcmd/widgets/desktop_video_preview.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/storage.dart';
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
                : width / Style.aspectRatio16x9 + 90 * textScale,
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
    expect(find.byTooltip('在浏览器中打开 · 鼠标中键'), findsNothing);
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
