import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/enum_with_label.dart';

enum MineTabType implements EnumWithLabel {
  favorite('我的收藏'),
  history('观看记录'),
  later('稍后再看'),
  sub('我的订阅');

  String localizedLabel(AppLocalizations l10n) => switch (this) {
    .favorite => l10n.mineFavorites,
    .history => l10n.mineWatchHistory,
    .later => l10n.mineWatchLater,
    .sub => l10n.mineSubscriptions,
  };

  static const Set<MineTabType> kDefault = {.favorite};

  @override
  final String label;

  const MineTabType(this.label);
}
