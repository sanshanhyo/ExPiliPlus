import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/enum_with_label.dart';

// Indices are persisted by BarSetPage. Append new entries at the end.
enum DesktopSidebarShortcut implements EnumWithLabel {
  watchLater('稍后再看'),
  history('历史记录'),
  messages('信息通知'),
  favorites('收藏'),
  offline('离线缓存');

  const DesktopSidebarShortcut(this.label);
  @override
  final String label;

  String localizedLabel(AppLocalizations l10n) => switch (this) {
    watchLater => l10n.mineWatchLater,
    history => l10n.mineWatchHistory,
    messages => l10n.navigationMessages,
    favorites => l10n.memberTabFavorites,
    offline => l10n.mineDownloads,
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
