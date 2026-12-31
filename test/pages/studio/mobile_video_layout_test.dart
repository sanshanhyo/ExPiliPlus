import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/common/widgets/video_card/studio_video_template.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/home/widgets/desktop_home_modules.dart';
import 'package:yuri/services/desktop_watch_history.dart';
import 'package:yuri/pages/studio/studio_media_geometry.dart';
import 'package:yuri/services/lua/lua_video_hooks.dart';
import 'package:yuri/utils/storage.dart';

void main() {
  late Box<dynamic> store;
  setUp(() async {
    store = await Hive.openBox<dynamic>(
      'mobile-card-preview',
      bytes: Uint8List(0),
    );
    GStorage.setting = store;
    StudioLayout.attach(store, mobile: true, tablet: false, landscape: false);
  });
  tearDown(() async {
    StudioLayout.attach(store, mobile: false);
    await store.close();
  });

  testWidgets(
    'recent history is opted in only while its mobile shelves are mounted',
    (tester) async {
      final history = DesktopWatchHistory.instance;
      expect(history.mobileListening, isFalse);
      final group = StudioGroup(
        horizontal: true,
        children: const ['recent', 'recent#1'],
      );
      final layout = const StudioLayout().withTree(
        StudioGroup(horizontal: false, children: ['header', group, 'feed']),
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SizedBox(
              width: 390,
              child: DesktopHomeModules(
                header: const SizedBox(height: 84),
                feed: const Text('feed'),
                layout: layout,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(history.mobileListening, isTrue);
      final buttons = find.byIcon(Icons.history_rounded);
      expect(buttons, findsNWidgets(2));
      expect(
        tester.getCenter(buttons.first).dy,
        tester.getCenter(buttons.last).dy,
      );
      expect(history.resumableVideos, isEmpty);
      await tester.pumpWidget(const SizedBox());
      expect(history.mobileListening, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'mobile player presents only actions supported by the current source',
    () {
      bool shown(
        String id, {
        bool file = false,
        bool series = false,
        bool wide = false,
      }) => MobileStudioControlStrip.available(
        id,
        series: series,
        wide: wide,
        file: file,
      );
      expect(shown('prev'), isFalse);
      expect(shown('prev', series: true), isTrue);
      expect(shown('episode', series: true), isTrue);
      expect(shown('episode', file: true, series: true), isFalse);
      expect(shown('quality'), isFalse);
      expect(shown('quality', wide: true), isTrue);
      expect(shown('quality', wide: true, file: true), isFalse);
      expect(shown('lua:button.test', file: true), isFalse);
      expect(shown('lua:button.test'), isTrue);
      expect(shown('play'), isTrue);
      expect(shown('fullscreen'), isTrue);
    },
  );

  testWidgets(
    'mobile toolbar honors drag order and split with button bindings',
    (tester) async {
      var called = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 360,
                child: MobileStudioControlStrip(
                  order: const [
                    'speed',
                    'play',
                    'space',
                    'lua:demo',
                    'fullscreen',
                  ],
                  extent: 44,
                  controls: {
                    'speed': const Icon(Icons.speed),
                    'play': const Icon(Icons.play_arrow),
                    'time': const Text('time'),
                    'lua:demo': IconButton(
                      icon: const Icon(Icons.extension_outlined),
                      onPressed: () => called++,
                    ),
                    'fullscreen': const Icon(Icons.fullscreen),
                  },
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text('time'), findsNothing);
      final left = tester.getCenter(find.byIcon(Icons.play_arrow));
      expect(tester.getCenter(find.byIcon(Icons.speed)).dx, lessThan(left.dx));
      expect(
        tester.getCenter(find.byIcon(Icons.extension_outlined)).dx,
        greaterThan(left.dx + 140),
      );
      expect(tester.getSize(find.byType(MobileStudioControlStrip)).height, 44);
      await tester.tap(find.byIcon(Icons.extension_outlined));
      expect(called, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'full mobile controls wrap on a small screen and fit on a wide one',
    (tester) async {
      final order = StudioArea.player.platformDefaults;
      for (final width in [320.0, 760.0]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: width,
                  child: MobileStudioControlStrip(
                    order: order,
                    extent: 34,
                    controls: {
                      for (final id in order)
                        if (id != 'space')
                          id: SizedBox(
                            width: id == 'time' ? 85 : 34,
                            height: 34,
                            child: const Icon(Icons.play_arrow),
                          ),
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        final play = tester.getCenter(
          find.byKey(const ValueKey('mobile-control-play')),
        );
        final full = tester.getCenter(
          find.byKey(const ValueKey('mobile-control-fullscreen')),
        );
        expect(full.dy, width < 500 ? greaterThan(play.dy) : equals(play.dy));
        expect(tester.takeException(), isNull);
      }
    },
  );
  for (final mode in LibraryLayout.values) {
    testWidgets(
      'mobile ${mode.name} video uses the current orientation without moving the trailing action',
      (tester) async {
        final standard = const StudioLayout().withItems(.card, [
          'title',
          'cover',
          'date',
        ]);
        final wide = const StudioLayout().withItems(.card, [
          'cover',
          'author',
          'title',
        ]);
        await StudioBook(
          StudioProfiles.initial(standard),
          StudioProfiles.initial(wide),
        ).save();
        var taps = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StudioCardScope(
                child: Center(
                  child: SizedBox(
                    width: 290,
                    height: 290,
                    child: LibraryItem(
                      layout: mode,
                      video: const LibraryVideoFields(
                        author: 'owner',
                        date: 'yesterday',
                      ),
                      cover: const ColoredBox(
                        key: ValueKey('cover'),
                        color: Colors.pink,
                      ),
                      title: const Text('title'),
                      detail: const Text('stats'),
                      trailing: IconButton(
                        icon: const Icon(Icons.more_horiz),
                        onPressed: () => taps++,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final cover = find.byKey(const ValueKey('cover'));
        Offset center(Finder f) => tester.getCenter(f);
        final title = find.text('title');
        expect(find.text('owner'), findsNothing);
        expect(find.text('stats'), findsNothing);
        expect(find.text('yesterday'), findsOneWidget);
        expect(find.byType(LuaVideoBadge), findsNothing);
        expect(
          mode == LibraryLayout.grid
              ? center(cover).dy > center(title).dy
              : center(cover).dx > center(title).dx,
          isTrue,
        );
        StudioLayout.applyOrientation(true);
        await tester.pumpAndSettle();
        expect(find.text('yesterday'), findsNothing);
        expect(center(find.text('owner')).dy, lessThan(center(title).dy));
        expect(
          mode == LibraryLayout.grid
              ? center(cover).dy < center(title).dy
              : center(cover).dx < center(title).dx,
          isTrue,
        );
        await tester.tap(find.byIcon(Icons.more_horiz));
        expect(taps, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('non-video library rows keep their original labels', (
    tester,
  ) async {
    await const StudioLayout().withItems(.card, ['cover']).save();
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            child: LibraryItem(
              layout: LibraryLayout.list,
              title: Text('folder'),
              subtitle: Text('folder subtitle'),
              cover: SizedBox(),
            ),
          ),
        ),
      ),
    );
    expect(find.text('folder'), findsOneWidget);
    expect(find.text('folder subtitle'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
