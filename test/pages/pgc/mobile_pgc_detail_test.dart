import 'dart:typed_data';

import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/result.dart';
import 'package:ex_piliplus/pages/member/widget/mobile_member_hero.dart';
import 'package:ex_piliplus/pages/pgc_detail/season_art.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);

  test(
    'season chooses landscape artwork and falls back to the episode frame',
    () {
      final item = PgcInfoModel.fromJson({
        'horizontal_cover_169': 'https://example.org/landscape',
        'cover': 'https://example.org/poster',
        'styles': [
          '动画',
          {'name': '奇幻'},
        ],
        'episodes': [
          {'cover': 'https://example.org/frame', 'ep_id': 5},
          {'ep_id': 6},
        ],
        'user_status': {
          'progress': {'last_ep_id': 6, 'last_time': 42},
        },
      });
      expect(seasonArtwork(item), 'https://example.org/landscape');
      expect(item.styles, ['动画', '奇幻']);
      expect(item.findEpisode().$1?.epId, 6);
      item.landscapeCover = null;
      expect(seasonArtwork(item), 'https://example.org/frame');
    },
  );

  testWidgets('browsing or opening synopsis never triggers play', (t) async {
    final progress = ValueNotifier(0.0);
    addTearDown(progress.dispose);
    final item = PgcInfoModel.fromJson({
      'title': '没有封面时也能查看的长篇作品名称',
      'evaluate': '这一段是作品简介',
      'season_id': 123,
      'rating': {'score': 9.1},
      'styles': ['动画', '冒险'],
    });
    var played = 0;
    var details = 0;
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 650),
              textScaler: TextScaler.linear(1.4),
            ),
            child: SingleChildScrollView(
              child: SizedBox(
                width: 320,
                child: MobileMemberBackdrop(
                  collapse: progress,
                  child: PgcSeasonArtwork(
                    item: item,
                    current: null,
                    resume: true,
                    initialFollowStatus: 0,
                    stretch: progress,
                    onDetails: () => details++,
                    onPlay: () => played++,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('★ 9.1'), findsOneWidget);
    expect(played, 0);
    await t.ensureVisible(find.text(item.evaluate!));
    await t.tap(find.text(item.evaluate!));
    expect(details, 1);
    expect(played, 0);
    await t.tap(find.text('继续观看'));
    expect(played, 1);
    expect(t.takeException(), isNull);
  });
}
