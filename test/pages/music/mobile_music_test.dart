import 'dart:typed_data';

import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/music/bgm_detail.dart';
import 'package:ex_piliplus/models_new/space/space_audio/item.dart';
import 'package:ex_piliplus/models_new/space/space_audio/statistic.dart';
import 'package:ex_piliplus/pages/member_audio/widgets/item.dart';
import 'package:ex_piliplus/pages/music/widget/mobile_music_page.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() async {
    GStorage.setting = await Hive.openBox<dynamic>(
      'music-layouts',
      bytes: Uint8List(0),
    );
  });
  tearDownAll(() => GStorage.setting.close());
  Future<void> show(WidgetTester tester, Widget content) async {
    tester.view.physicalSize = const Size(320, 690);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: Scaffold(body: content),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'all three member audio layouts reserve a square, including large type',
    (tester) async {
      for (final layout in LibraryLayout.values) {
        await show(
          tester,
          CustomScrollView(
            slivers: [
              LibrarySliver(
                layout: layout,
                coverAspectRatio: 1,
                itemCount: 3,
                itemBuilder: (_, i) => MemberAudioItem(
                  SpaceAudioItem(
                    id: i,
                    uid: 123,
                    title: 'Recording $i ' * 10,
                    ctime: 1733233333000,
                    statistic: Statistic(play: 55, comment: 6),
                  ),
                  layout: layout,
                ),
              ),
            ],
          ),
        );
        final size = tester.getSize(find.byType(AspectRatio).first);
        expect(size.width, closeTo(size.height, .01));
        expect(tester.takeException(), isNull);
      }
    },
  );
  testWidgets('BGM artwork preserves metadata without a fake playback action', (
    tester,
  ) async {
    final stretch = ValueNotifier(0.0);
    addTearDown(stretch.dispose);
    await show(
      tester,
      SingleChildScrollView(
        child: MusicArtwork(
          item: MusicDetail.fromJson({
            'music_title': 'Music',
            'album': 'Studio',
            'origin_artist': 'Test author',
            'listen_pv': 1,
            'music_relation': 20,
            'hot_song_heat': {
              'last_heat': 6,
              'song_heat': [
                {'date': 1733233333, 'heat': 6},
              ],
            },
          }),
          musicId: '100',
          stretch: stretch,
          onSearch: () {},
        ),
      ),
    );
    expect(find.text('Music'), findsOneWidget);
    expect(find.byIcon(Icons.play_circle_outline_rounded), findsNothing);
    expect(find.byType(LineChart), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'constant heat data keeps its real values and nonzero chart bounds',
    (tester) async {
      await show(
        tester,
        MusicHeatChart(
          points: List.generate(
            4,
            (i) => SongHeat(date: 1733233333 + 86400 * i, heat: 28),
          ),
        ),
      );
      final data = tester.widget<LineChart>(find.byType(LineChart)).data;
      expect(data.maxY, greaterThan(data.minY));
      expect(
        data.lineBarsData.single.spots.map((s) => s.y),
        everyElement(28.0),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
