import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/models/common/enum_with_label.dart';

// Indices are persisted by BarSetPage. Append new entries at the end.
enum DesktopSidebarShortcut implements EnumWithLabel {
  watchLater('稍后再看'),
  history('历史记录'),
  messages('信息通知'),
  favorites('收藏'),
  offline('离线缓存'),
  search('搜索'),
  subscription('订阅'),
  comments('评论历史'),
  prediction('预测中心'),
  following('我的关注'),
  settings('设置'),
  hot('热门'),
  live('直播'),
  ranking('排行榜'),
  bangumi('番剧');

  const DesktopSidebarShortcut(this.label);
  @override
  final String label;

  String localizedLabel(AppLocalizations l10n) => switch (this) {
    watchLater => l10n.mineWatchLater,
    history => l10n.mineWatchHistory,
    messages => l10n.navigationMessages,
    favorites => l10n.memberTabFavorites,
    offline => l10n.mineDownloads,
    search => l10n.commonSearch,
    subscription => l10n.mineSubscriptions,
    comments => l10n.mineCommentHistory,
    prediction => l10n.predictionSquareTitle,
    following => l10n.mineFollowing,
    settings => l10n.settingsTitle,
    hot => l10n.navigationTrending,
    live => l10n.navigationLive,
    ranking => l10n.homeRankings,
    bangumi => l10n.navigationAnime,
  };

  static List<DesktopSidebarShortcut> resolve(
    Object? stored, {
    required bool showWatchLater,
  }) {
    if (stored is! List) return [if (showWatchLater) watchLater, messages];
    return [
      for (final index in stored.toSet())
        if (index is int && index >= 0 && index < values.length) values[index],
    ];
  }
}
