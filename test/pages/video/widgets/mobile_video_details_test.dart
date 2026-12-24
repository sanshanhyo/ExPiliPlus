import 'dart:typed_data';

import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/common/widgets/video_card/video_card_h.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/model_hot_video_item.dart';
import 'package:ex_piliplus/pages/video/related/controller.dart';
import 'package:ex_piliplus/pages/video/related/view.dart';
import 'package:ex_piliplus/pages/video/widgets/mobile_video_details.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: MediaQuery(
    data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
    child: Scaffold(body: SizedBox(width: 320, child: child)),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);

  testWidgets(
    'mobile video tabs follow tap and swipe with playlist and comments',
    (tester) async {
      final tabs = TabController(length: 3, vsync: tester);
      addTearDown(tabs.dispose);
      int? tapped;
      await tester.pumpWidget(
        _app(
          Column(
            children: [
              MobileVideoTabs(
                controller: tabs,
                labels: const [Text('简介'), Text('评论 12.3万'), Text('播放列表')],
                onTap: (value) => tapped = value,
                actions: const [SizedBox(width: 68), SizedBox(width: 44)],
              ),
              Expanded(
                child: TabBarView(
                  controller: tabs,
                  children: const [
                    Text('a'),
                    Text('b'),
                    Text('c'),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
      await tester.tap(find.text('评论 12.3万'));
      await tester.pumpAndSettle();
      expect(tapped, 1);
      expect(tabs.index, 1);
      await tester.drag(find.byType(TabBarView), const Offset(-250, 0));
      await tester.pumpAndSettle();
      expect(tabs.index, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('unavailable and high-contrast covers skip palette work', (
    tester,
  ) async {
    for (final highContrast in [false, true]) {
      await tester.pumpWidget(
        _app(
          MediaQuery(
            data: MediaQueryData(highContrast: highContrast),
            child: VideoCoverTint(
              cover: highContrast ? 'https://example.invalid/cover.jpg' : '',
              child: const VideoCoverFade(),
            ),
          ),
        ),
      );
      expect(
        find.descendant(
          of: find.byType(VideoCoverTint),
          matching: find.byType(DecoratedBox),
        ),
        findsNothing,
      );
    }
  });

  testWidgets('collapsed playback joins and glass fallback share the surface', (
    tester,
  ) async {
    for (final contrast in [false, true]) {
      await tester.pumpWidget(
        _app(
          MediaQuery(
            data: MediaQueryData(highContrast: contrast),
            child: const VideoCoverTint(
              cover: '',
              child: VideoCollapsedGlass(progress: 1, child: Text('立即播放')),
            ),
          ),
        ),
      );
      final bar = find.byType(VideoCollapsedGlass);
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: bar,
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .decoration
              as BoxDecoration;
      final gradient = decoration.gradient as LinearGradient;
      final edge = VideoCoverTint.edge(tester.element(bar));
      expect(gradient.colors.first, edge);
      expect(gradient.colors.last, edge);
      expect(gradient.colors[1].a, contrast ? 1 : lessThan(1));
      expect(
        find.byType(BackdropFilter),
        contrast ? findsNothing : findsOneWidget,
      );
      expect(find.text('立即播放'), findsOneWidget);
    }
  });

  testWidgets('related videos render in all library modes independently', (
    tester,
  ) async {
    final controller = Get.put(
      RelatedController(autoQuery: false, initialBvid: 'demo'),
      tag: 'demo',
    );
    addTearDown(() => Get.delete<RelatedController>(tag: 'demo', force: true));
    controller.loadingState.value = Success([
      for (int i = 0; i < 3; ++i)
        HotVideoItemModel.fromJson({
          'title': 'A long related title for a video on a narrow phone $i',
          'owner': {'name': 'Creator'},
          'duration': 120,
          'stat': {'view': 1200, 'danmaku': 9},
        }),
    ]);
    for (final layout in LibraryLayout.values) {
      await GStorage.setting.put(SettingBoxKey.mobileLibraryLayouts, {
        'videoRelated': layout.name,
        'fav': 'grid',
      });
      await tester.pumpWidget(
        _app(
          CustomScrollView(
            slivers: [
              RelatedVideoPanel(
                key: ValueKey(layout),
                heroTag: 'demo',
                mobile: true,
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      expect(find.text('相关视频'), findsOneWidget);
      expect(
        tester.widget<VideoCardH>(find.byType(VideoCardH).first).libraryLayout,
        layout,
      );
      expect(tester.takeException(), isNull);
    }
  });
}
