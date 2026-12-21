import 'package:ex_piliplus/models/common/home_tab_type.dart';
import 'package:ex_piliplus/models_new/history/history.dart';
import 'package:ex_piliplus/models_new/history/list.dart';
import 'package:ex_piliplus/pages/pgc/desktop_pgc_history.dart';
import 'package:flutter_test/flutter_test.dart';

HistoryItemModel entry(
  int id,
  String title,
  String badge, {
  int progress = 20,
}) => HistoryItemModel(
  history: History(business: 'pgc', epid: id),
  title: title,
  badge: badge,
  progress: progress,
  duration: 90,
);

void main() {
  test(
    'separates anime and cinema and retains episode resume milliseconds',
    () {
      final anime = entry(1, '星空', '番剧');
      final domestic = entry(2, '山', '国创');
      final film = entry(3, '海', '电影');
      final series = entry(4, '云', '')..tagName = '电视剧';
      final recent = [
        anime,
        domestic,
        film,
        series,
        entry(5, '未知', '未知'),
        entry(6, '投稿', '番剧')..history.business = 'archive',
      ];
      expect(DesktopPgcHistory.select(HomeTabType.bangumi, recent), [
        anime,
        domestic,
      ]);
      expect(DesktopPgcHistory.select(HomeTabType.cinema, recent), [
        film,
        series,
      ]);
      expect(anime.playbackProgress, 20000);
    },
  );
  test(
    'keeps most recent incomplete shows and skips stale or invalid entries',
    () {
      final newest = entry(2, '星空', '番剧');
      expect(
        DesktopPgcHistory.select(HomeTabType.bangumi, [
          newest,
          entry(2, '重复', '番剧'),
          entry(1, '星空', '番剧'),
          entry(3, '山', '番剧', progress: -1),
          entry(4, '山', '番剧'),
          entry(5, '海', '番剧', progress: 90),
          entry(6, '云', '番剧', progress: 0),
          entry(0, '无效', '番剧'),
          entry(7, '', '番剧'),
          entry(8, '缺失', '番剧')..duration = null,
        ]),
        [newest],
      );
    },
  );
}
