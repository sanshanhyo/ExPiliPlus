import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/image/image_save.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/stat/stat.dart';
import 'package:ex_piliplus/models/common/stat_type.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_rank/pgc_rank_item_model.dart';
import 'package:ex_piliplus/utils/app_scheme.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

class PgcRankItem extends StatelessWidget {
  const PgcRankItem({super.key, required this.item, this.mobile = false});

  final bool mobile;

  final PgcRankItemModel item;

  void onLongPress() => showPgcCover(title: item.title, cover: item.cover);

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () {
          if (mobile && PlatformUtils.isMobile) {
            PageUtils.browsePgc(seasonId: item.seasonId, url: item.url);
          } else if (item.url != null) {
            PiliScheme.routePushFromUrl(item.url!);
          }
        },
        onLongPress: onLongPress,
        onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
        child: mobile
            ? _mobileContent(context)
            : Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Style.safeSpace,
                  vertical: 5,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AspectRatio(
                      aspectRatio: Style.aspectRatio3x4,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          return NetworkImgLayer(
                            width: constraints.maxWidth,
                            height: constraints.maxHeight,
                            src: item.cover,
                            borderRadius: const BorderRadius.all(
                              Radius.circular(6),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(item.title!),
                          ),
                          if (item.newEp?.indexShow?.isNotEmpty == true) ...[
                            Text(
                              item.newEp!.indexShow!,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1,
                                color: Theme.of(context).colorScheme.outline,
                                overflow: TextOverflow.clip,
                              ),
                            ),
                            const SizedBox(height: 4),
                          ],
                          Row(
                            children: [
                              StatWidget(
                                type: StatType.play,
                                value: item.stat!.view,
                              ),
                              const SizedBox(width: 8),
                              StatWidget(
                                type: StatType.follow,
                                value: item.stat!.follow,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _mobileContent(BuildContext context) {
    final theme = Theme.of(context);
    final episode = item.newEp?.indexShow;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          NetworkImgLayer(
            width: 78,
            height: 104,
            src: item.cover,
            borderRadius: BorderRadius.circular(10),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                Text(
                  item.title ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (episode != null && episode.isNotEmpty)
                  Text(
                    episode,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                if (item.stat case final stats?)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 12,
                      children: [
                        StatWidget(type: StatType.play, value: stats.view ?? 0),
                        StatWidget(
                          type: StatType.follow,
                          value: stats.follow ?? 0,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
