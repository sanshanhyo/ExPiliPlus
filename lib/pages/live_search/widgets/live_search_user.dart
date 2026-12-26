import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/assets.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/models/common/image_type.dart';
import 'package:ex_piliplus/models_new/live/live_search/user_item.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/num_ext.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:material_ui/material_ui.dart';

class LiveSearchUserItem extends StatelessWidget {
  const LiveSearchUserItem({
    super.key,
    required this.item,
  });

  final LiveSearchUserItemModel item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = TextStyle(
      fontSize: 13,
      color: theme.colorScheme.outline,
    );
    if (PlatformUtils.isMobile) {
      final colors = theme.colorScheme;
      return Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () => PageUtils.toLiveRoom(item.roomid),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                NetworkImgLayer(
                  src: item.face,
                  width: 52,
                  height: 52,
                  type: ImageType.avatar,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: colors.outlineVariant.withValues(alpha: .3),
                          width: .5,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.name ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                context.l10n.liveSearchUserStats(
                                  item.areaName ?? '',
                                  NumUtils.numFormat(item.fansNum ?? 0),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: style,
                              ),
                            ],
                          ),
                        ),
                        if (item.liveStatus == 1)
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Image.asset(
                              Assets.livingRect,
                              height: 14,
                              cacheHeight: 14.cacheSize(context),
                            ),
                          ),
                        const Icon(Icons.chevron_right_rounded, size: 20),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => PageUtils.toLiveRoom(item.roomid),
        child: Row(
          children: [
            const SizedBox(width: 15),
            NetworkImgLayer(
              src: item.face,
              width: 42,
              height: 42,
              type: ImageType.avatar,
            ),
            const SizedBox(width: 10),
            Column(
              mainAxisSize: MainAxisSize.max,
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Text(
                      item.name!,
                      style: const TextStyle(
                        fontSize: 14,
                      ),
                    ),
                    if (item.liveStatus == 1) ...[
                      const SizedBox(width: 10),
                      Image.asset(
                        height: 14,
                        cacheHeight: 14.cacheSize(context),
                        Assets.livingRect,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  context.l10n.liveSearchUserStats(
                    item.areaName ?? '',
                    NumUtils.numFormat(item.fansNum ?? 0),
                  ),
                  style: style,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
