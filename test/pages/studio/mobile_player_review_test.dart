import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/common/widgets/player_bar.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/studio/studio_editor.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/pages/studio/studio_media_geometry.dart';
import 'package:yuri/plugin/pl_player/widgets/common_btn.dart';
import 'package:yuri/utils/storage.dart';

void main() {
  late Box<dynamic> store;
  setUp(() async {
    store = await Hive.openBox<dynamic>(
      'mobile-player-review',
      bytes: Uint8List(0),
    );
    GStorage.setting = store;
    StudioLayout.attach(store, mobile: true, tablet: false, landscape: false);
  });
  tearDown(() async {
    StudioLayout.attach(store, mobile: false);
    await store.close();
  });

  Finder key(String name) => find.byKey(ValueKey(name));
  Finder piece(String id) => key('studio-piece-$id');
  Finder slot(String id) => key('mobile-control-$id');

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      '$platform player canvas uses playback viewport, not inset card width',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData.dark().copyWith(platform: platform),
              locale: const Locale('zh'),
              localizationsDelegates: appLocalizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const Scaffold(
                body: StudioEditor(initialArea: StudioArea.player),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final strip = find.byType(MobileStudioControlStrip);
          expect(tester.getSize(strip).width, 370);
          expect(find.byType(PlayerBar), findsOneWidget);
          expect(piece('prev'), findsNothing);
          expect(piece('fit'), findsNothing);
          expect(piece('quality'), findsNothing);
          expect(piece('subtitle'), findsNothing);
          expect(piece('viewPoints'), findsNothing);
          expect(piece('dmChart'), findsNothing);
          await tester.tap(find.text('单集').first);
          await tester.pumpAndSettle();
          expect(piece('prev'), findsOneWidget);
          expect(piece('episode'), findsOneWidget);
          await tester.tap(key('studio-player-fullscreen'));
          await tester.pumpAndSettle();
          expect(piece('fit'), findsOneWidget);
          expect(piece('quality'), findsOneWidget);
          await tester.tap(key('studio-player-extras'));
          await tester.pumpAndSettle();
          expect(piece('subtitle'), findsOneWidget);
          expect(piece('viewPoints'), findsOneWidget);
          expect(find.byType(PlayerBar), findsOneWidget);
          expect(tester.takeException(), isNull);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }
  testWidgets(
    'live phone actions follow spacer across rows and metadata refresh',
    (tester) async {
      var taps = 0;
      Future<void> draw(
        List<String> order,
        MobilePlayerCapabilities caps,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 335,
                  child: MobileStudioControlStrip(
                    order: order,
                    extent: 44,
                    controls: {
                      for (final id in order.where(caps.supports))
                        if (id != 'space')
                          id: ComBtn(
                            width: MobileStudioControlStrip.slotWidth(id),
                            height: 30,
                            tooltip: id,
                            onTap: () => taps++,
                            icon: const Icon(Icons.play_arrow),
                          ),
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      const limited = MobilePlayerCapabilities(
        series: false,
        wide: true,
        quality: false,
      );
      const series = MobilePlayerCapabilities(
        series: true,
        wide: true,
        chapters: true,
        subtitles: true,
        translation: true,
      );
      final order = StudioArea.player.platformDefaults;
      await draw(order, limited);
      expect(find.byType(PlayerBar), findsOneWidget);
      expect(slot('subtitle'), findsNothing);
      expect(slot('quality'), findsNothing);
      expect(slot('viewPoints'), findsNothing);
      expect(slot('aiTranslate'), findsNothing);
      await draw(order, series);
      expect(find.byType(PlayerBar), findsNWidgets(2));
      expect(
        tester.getCenter(slot('episode')).dy,
        greaterThan(tester.getCenter(slot('next')).dy),
      );
      final reordered = [...order]..remove('space');
      reordered.insert(reordered.indexOf('episode') + 1, 'space');
      await draw(reordered, series);
      expect(
        tester.getCenter(slot('episode')).dy,
        equals(tester.getCenter(slot('play')).dy),
      );
      expect(
        tester.getCenter(slot('fit')).dy,
        greaterThan(tester.getCenter(slot('play')).dy),
      );
      await tester.tap(slot('fullscreen'));
      expect(taps, 1);
      final height = tester
          .getSize(find.byType(MobileStudioControlStrip))
          .height;
      expect(height, 88);
      expect(MobileStudioControlStrip.subtitleClearance(height + 24 + 14), 126);
      await draw(reordered, limited);
      expect(find.byType(PlayerBar), findsOneWidget);
      expect(MobileStudioControlStrip.subtitleClearance(62), 70);
    },
  );
}
