import 'package:yuri/http/user.dart';
import 'package:yuri/models/common/home_tab_type.dart';
import 'package:yuri/models_new/history/list.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/page_utils.dart';

/// Read only the history account. A failed history request must not block
/// discovery, and a response from a previous account must never be displayed.
abstract final class DesktopPgcHistory {
  static Future<List<HistoryItemModel>> load(HomeTabType tabType) async {
    final account = Accounts.history;
    if (!account.isLogin) return const [];
    try {
      final result = await UserHttp.historyList(
        type: 'all',
        ps: 30,
        account: account,
      );
      final current = Accounts.history;
      if (!current.isLogin || current.mid != account.mid) return const [];
      return select(tabType, result.dataOrNull?.list ?? const []);
    } catch (_) {
      return const [];
    }
  }

  /// The cursor is newest first. A finished newer episode must also mask
  /// stale unfinished records from the same show.
  static List<HistoryItemModel> select(
    HomeTabType tabType,
    Iterable<HistoryItemModel> recent,
  ) {
    final seenShows = <String>{};
    final seenEpisodes = <int>{};
    final items = <HistoryItemModel>[];
    for (final item in recent) {
      final history = item.history;
      final episode = history.epid;
      final title = item.title?.trim();
      if (history.business != 'pgc' ||
          episode == null ||
          episode <= 0 ||
          title == null ||
          title.isEmpty ||
          (HomeTabType.fromHistoryLabel(item.badge) ??
                  HomeTabType.fromHistoryLabel(item.tagName)) !=
              tabType ||
          !seenEpisodes.add(episode) ||
          !seenShows.add(title)) {
        continue;
      }
      final progress = item.progress ?? 0;
      if (progress <= 0 || progress >= (item.duration ?? 0)) continue;
      items.add(item);
    }
    return items;
  }

  static Future<void> open(HistoryItemModel item) => PageUtils.viewPgc(
    epId: item.history.epid,
    progress: item.playbackProgress,
  );
}
