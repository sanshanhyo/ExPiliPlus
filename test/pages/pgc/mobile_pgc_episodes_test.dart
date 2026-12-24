import 'dart:typed_data';

import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/episode.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/result.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/season.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/section.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/user_progress.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/user_status.dart';
import 'package:ex_piliplus/pages/video/introduction/pgc/widgets/mobile_pgc_episodes.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() async {
    GStorage.setting = await Hive.openBox<dynamic>(
      'pgc-layouts',
      bytes: Uint8List(0),
    );
  });
  tearDownAll(() => GStorage.setting.close());

  Future<void> show(
    WidgetTester tester,
    PgcInfoModel model, {
    EpisodeItem? current,
    ValueChanged<EpisodeItem>? play,
    ValueChanged<int>? season,
    bool sliver = false,
  }) async {
    tester.view.physicalSize = const Size(320, 690);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final selector = MobilePgcEpisodes(
      item: model,
      current: current,
      sliver: sliver,
      onSeason: season ?? (_) {},
      onPlay: play ?? (_) {},
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: Scaffold(
            body: sliver ? CustomScrollView(slivers: [selector]) : selector,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'selects real entries in both orders without mutating the playback queue',
    (tester) async {
      final entries = List.generate(
        123,
        (i) => EpisodeItem(epId: i + 1, title: '${i + 1}', duration: 100000),
      );
      EpisodeItem? selected;
      await show(
        tester,
        PgcInfoModel(
          type: 1,
          episodes: entries,
          userStatus: UserStatus(
            progress: UserProgress.fromJson({
              'last_ep_id': 101,
              'last_time': 35,
            }),
          ),
        ),
        current: entries[100],
        play: (ep) => selected = ep,
      );
      expect(find.byIcon(Icons.view_list_rounded), findsOneWidget);
      expect(find.text('101–123'), findsOneWidget);
      expect(
        tester.widget<GlassProgress>(find.byType(GlassProgress)).value,
        .35,
      );
      await tester.tap(find.text('102'));
      expect(selected, same(entries[101]));
      await tester.tap(find.byTooltip('Descending'));
      await tester.pumpAndSettle();
      expect(find.text('123–74'), findsOneWidget);
      await tester.tap(find.text('123'));
      expect(selected, same(entries.last));
      expect(entries.first.epId, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('movie defaults to posters and stores a manual list preference', (
    tester,
  ) async {
    final model = PgcInfoModel(
      type: 2,
      episodes: [EpisodeItem(epId: 1, title: 'Movie')],
    );
    await show(tester, model, sliver: true);
    expect(find.byIcon(Icons.grid_view_rounded), findsOneWidget);
    await tester.tap(find.byTooltip('Layout'));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.text('List')));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await show(tester, model);
    expect(find.byIcon(Icons.view_agenda_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'only active section is highlighted and season selection is explicit',
    (tester) async {
      final special = EpisodeItem(epId: 14, title: 'Preview');
      int? season;
      EpisodeItem? played;
      await show(
        tester,
        PgcInfoModel(
          seasonId: 1,
          seasons: [
            Season(seasonId: 1, seasonTitle: 'S1'),
            Season(seasonId: 2, seasonTitle: 'S2'),
          ],
          episodes: [EpisodeItem(epId: 9, title: 'Episode')],
          sections: [
            Section(title: 'Extras', episodes: [special]),
          ],
        ),
        current: special,
        play: (ep) => played = ep,
        season: (value) => season = value,
      );
      expect(find.text('Preview'), findsOneWidget);
      expect(find.text('Episode'), findsNothing);
      await tester.tap(find.text('S2'));
      expect(season, 2);
      expect(played, isNull);
      await tester.tap(find.text('Preview'));
      expect(played, same(special));
      expect(tester.takeException(), isNull);
    },
  );
}
