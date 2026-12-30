import 'package:yuri/models/common/enum_with_label.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/common/common_controller.dart';
import 'package:yuri/pages/hot/controller.dart';
import 'package:yuri/pages/hot/view.dart';
import 'package:yuri/pages/live/controller.dart';
import 'package:yuri/pages/live/view.dart';
import 'package:yuri/pages/pgc/controller.dart';
import 'package:yuri/pages/pgc/view.dart';
import 'package:yuri/pages/rank/controller.dart';
import 'package:yuri/pages/rank/view.dart';
import 'package:yuri/pages/rcmd/controller.dart';
import 'package:yuri/pages/rcmd/view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

enum HomeTabType implements EnumWithLabel {
  live('直播'),
  rcmd('推荐'),
  hot('热门'),
  rank('分区'),
  bangumi('番剧'),
  cinema('影视'),
  ;

  @override
  final String label;
  const HomeTabType(this.label);

  /// Maps category labels returned by the history API in either Chinese script.
  static HomeTabType? fromHistoryLabel(String? label) => switch (label?.trim()) {
    '番剧' ||
    '番劇' ||
    '国创' ||
    '國創' ||
    '国产动画' ||
    '國產動畫' ||
    '番剧出差' ||
    '动画' ||
    '動畫' => HomeTabType.bangumi,
    '电影' ||
    '電影' ||
    '电视剧' ||
    '電視劇' ||
    '纪录片' ||
    '紀錄片' ||
    '综艺' ||
    '綜藝' ||
    '影视' ||
    '影視' => HomeTabType.cinema,
    _ => null,
  };

  String localizedLabel(AppLocalizations l10n) => switch (this) {
    .live => l10n.navigationLive,
    .rcmd => l10n.navigationRecommended,
    .hot => l10n.navigationTrending,
    .rank => l10n.navigationCategories,
    .bangumi => l10n.navigationAnime,
    .cinema => l10n.navigationMoviesAndTv,
  };

  ScrollOrRefreshMixin Function() get ctr => switch (this) {
    HomeTabType.live => Get.find<LiveController>,
    HomeTabType.rcmd => Get.find<RcmdController>,
    HomeTabType.hot => Get.find<HotController>,
    HomeTabType.rank => Get.find<RankController>,
    HomeTabType.bangumi ||
    HomeTabType.cinema => () => Get.find<PgcController>(tag: name),
  };

  Widget get page => switch (this) {
    HomeTabType.live => const LivePage(),
    HomeTabType.rcmd => const RcmdPage(),
    HomeTabType.hot => const HotPage(),
    HomeTabType.rank => const RankPage(),
    HomeTabType.bangumi => const PgcPage(tabType: HomeTabType.bangumi),
    HomeTabType.cinema => const PgcPage(tabType: HomeTabType.cinema),
  };
}
