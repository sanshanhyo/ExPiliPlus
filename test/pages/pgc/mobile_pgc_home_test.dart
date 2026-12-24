import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_index_result/list.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_timeline/episode.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_timeline/result.dart';
import 'package:ex_piliplus/pages/pgc/widgets/desktop_pgc_hero.dart';
import 'package:ex_piliplus/pages/pgc/widgets/mobile_pgc_shelves.dart';
import 'package:ex_piliplus/pages/pgc/widgets/mobile_pgc_spotlight.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget phone(Widget child) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
      child: SizedBox(width: 320, child: child),
    ),
  ),
);

void main() {
  testWidgets(
    'mobile spotlight separates browsing and playing and stays put until swiped',
    (t) async {
      final browsed = <int>[];
      final played = <int>[];
      await t.pumpWidget(
        phone(
          MobilePgcSpotlight(
            items: [
              PgcIndexItem(title: '第一季', seasonId: 1),
              PgcIndexItem(title: '第二季', seasonId: 2),
            ],
            anime: true,
            onFollowChanged: () {},
            load: (_) async => const PgcSpotlight(tags: ['★ 9.1']),
            onBrowse: browsed.add,
            onPlay: played.add,
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 10));
      await t.tap(find.text('第一季'));
      expect(browsed, [1]);
      expect(played, isEmpty);
      await t.drag(find.byType(PageView), const Offset(-280, 0));
      await t.pumpAndSettle();
      await t.tap(find.text('立即播放'));
      expect(played, [2]);
      expect(browsed, [1]);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'calendar defaults to today and sorts update times without reordering source data',
    (t) async {
      final episodes = [
        Episode(title: '晚', pubTime: '20:00'),
        Episode(title: '早', pubTime: '09:00'),
      ];
      await t.pumpWidget(
        phone(
          MobilePgcCalendar(
            days: [
              TimelineResult(date: '12-23', dayOfWeek: 3, episodes: []),
              TimelineResult(date: '12-24', isToday: 1, episodes: episodes),
            ],
            full: true,
            onFollowChanged: () {},
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        t.getTopLeft(find.text('早')).dy,
        lessThan(t.getTopLeft(find.text('晚')).dy),
      );
      expect(episodes.first.title, '晚');
      await t.tap(find.text('12-23'));
      await t.pumpAndSettle();
      expect(find.text('晚'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
}
