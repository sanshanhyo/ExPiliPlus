import 'package:yuri/common/widgets/video_card/studio_video_template.dart';
import 'package:yuri/utils/platform_utils.dart';
// 视频or合集
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/badge.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/svg/play_icon.dart';
import 'package:yuri/models/common/badge_type.dart';
import 'package:yuri/models/dynamics/result.dart';
import 'package:yuri/pages/dynamics/widgets/desktop_dynamic_video.dart';
import 'package:yuri/utils/num_utils.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';

Widget videoSeasonWidget(
  BuildContext context, {
  required int floor,
  required ThemeData theme,
  required DynamicItemModel item,
  required bool isSave,
  required bool isDetail,
  bool desktopFeed = false,
}) {
  // type archive  ugcSeason
  // archive 视频/显示发布人
  // ugcSeason 合集/不显示发布人

  DynamicArchiveModel? video = switch (item.type) {
    'DYNAMIC_TYPE_AV' => item.modules.moduleDynamic?.major?.archive,
    'DYNAMIC_TYPE_UGC_SEASON' => item.modules.moduleDynamic?.major?.ugcSeason,
    'DYNAMIC_TYPE_PGC' ||
    'DYNAMIC_TYPE_PGC_UNION' => item.modules.moduleDynamic?.major?.pgc,
    'DYNAMIC_TYPE_COURSES_SEASON' => item.modules.moduleDynamic?.major?.courses,
    _ => null,
  };

  if (video == null) {
    return const SizedBox.shrink();
  }

  final mobile = PlatformUtils.isMobile && !isSave;
  EdgeInsets padding;
  if (floor == 1) {
    padding = const EdgeInsets.symmetric(horizontal: 12);
  } else {
    padding = EdgeInsets.zero;
  }
  if (desktopFeed) {
    final template = StudioVideoTemplate.of(context);
    final data = [
      if (video.stat?.play case final play?) '▷ $play',
      ?video.stat?.danmu,
      ?video.durationText,
    ];
    final separate =
        template.order?.contains('stats') == true && data.isNotEmpty;
    final slots = {
      'cover': DesktopDynamicVideo(
        video: video,
        item: item,
        showStats: !separate,
      ),
      if (video.title case final title?)
        'title': Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall?.copyWith(
            height: 1.4,
            fontSize: template.titleSize,
          ),
        ),
      if (separate)
        'stats': Text(
          data.join('    '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall,
        ),
    };
    return Padding(
      padding: padding,
      child: Column(
        spacing: 8,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final id in template.order ?? const ['cover', 'title'])
            ?slots[id],
        ],
      ),
    );
  }
  final template = mobile ? StudioVideoTemplate.of(context) : null;
  final custom = template?.reordered == true;
  final slots = <String, Widget>{
    if (video.cover case final cover?)
      'cover': Stack(
        clipBehavior: Clip.none,
        children: [
          LayoutBuilder(
            builder: (context, constraints) => NetworkImgLayer(
              width: constraints.maxWidth,
              height: constraints.maxWidth / Style.aspectRatio,
              src: cover,
              quality: 40,
            ),
          ),
          if (video.badge?.text case final badge?)
            PBadge(
              text: badge == '充电专属' ? context.l10n.feedSupporterOnly : badge,
              top: 8.0,
              right: 10.0,
              bottom: null,
              left: null,
              type: switch (badge) {
                '充电专属' => PBadgeType.error,
                _ => PBadgeType.primary,
              },
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              height: 70,
              alignment: Alignment.bottomLeft,
              padding: const EdgeInsets.fromLTRB(10, 0, 8, 8),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black54,
                  ],
                ),
                borderRadius: .vertical(bottom: Style.imgRadius),
              ),
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  fontSize: theme.textTheme.labelMedium!.fontSize,
                  color: Colors.white,
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final tight =
                        mobile &&
                        constraints.maxWidth <
                            275 *
                                MediaQuery.textScalerOf(context).scale(12) /
                                12;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (video.durationText case final durationText?) ...[
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: tight
                                  ? (constraints.maxWidth - 30).clamp(
                                      0.0,
                                      double.infinity,
                                    )
                                  : double.infinity,
                            ),
                            child: DecoratedBox(
                              decoration: const BoxDecoration(
                                color: Colors.black45,
                                borderRadius: .all(.circular(4)),
                              ),
                              child: Text(
                                ' $durationText ',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        if (video.stat case final stat?
                            when !tight && !custom) ...[
                          Text(
                            context.l10n.feedPlayCount(
                              NumUtils.numFormat(stat.play),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            context.l10n.feedDanmakuCount(
                              NumUtils.numFormat(stat.danmu),
                            ),
                          ),
                        ],
                        const Spacer(),
                        PlayIcon(size: mobile ? (tight ? 24 : 36) : 50),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    if (video.title case final title?)
      'title': Text(
        title,
        maxLines: isDetail
            ? null
            : mobile
            ? 2
            : 1,
        style: mobile
            ? TextStyle(
                fontSize: template?.titleSize ?? 15,
                height: 1.4,
                fontWeight: FontWeight.w600,
              )
            : const TextStyle(fontWeight: FontWeight.bold),
        overflow: isDetail ? null : TextOverflow.ellipsis,
      ),
    if (video.stat case final stat? when custom)
      'stats': Text(
        [
          context.l10n.feedPlayCount(NumUtils.numFormat(stat.play)),
          context.l10n.feedDanmakuCount(NumUtils.numFormat(stat.danmu)),
        ].join('    '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall,
      ),
  };
  return Padding(
    padding: padding,
    child: Column(
      spacing: 6,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final id in template?.order ?? const ['cover', 'title'])
          ?slots[id],
      ],
    ),
  );
}
