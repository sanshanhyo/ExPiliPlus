import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/models/dynamics/result.dart';
import 'package:ex_piliplus/pages/dynamics_repost/view.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/request_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

class ActionPanel extends StatelessWidget {
  const ActionPanel({
    super.key,
    required this.item,
    this.timeline = false,
  });
  final DynamicItemModel item;
  final bool timeline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mobile = PlatformUtils.isMobile;
    final primary = theme.colorScheme.primary;
    final outline = timeline
        ? theme.colorScheme.onSurface.withValues(alpha: .82)
        : mobile
        ? theme.colorScheme.onSurfaceVariant
        : theme.colorScheme.outline;
    final moduleStat = item.modules.moduleStat!;
    final forward = moduleStat.forward!;
    final comment = moduleStat.comment!;
    final like = moduleStat.like!;
    final btnStyle = TextButton.styleFrom(
      tapTargetSize: .padded,
      padding: EdgeInsets.symmetric(horizontal: mobile ? 2 : 15),
      textStyle: timeline
          ? theme.textTheme.labelLarge
          : mobile
          ? theme.textTheme.labelMedium
          : null,
      foregroundColor: outline,
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        Expanded(
          child: Builder(
            builder: (context) {
              return TextButton.icon(
                onPressed: () => showGlassSheet(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  enableDrag: !PlatformUtils.isMobile,
                  isDismissible: !PlatformUtils.isMobile,
                  builder: (_) => RepostPanel(
                    item: item,
                    onSuccess: () {
                      int count = forward.count ?? 0;
                      forward.count = count + 1;
                      if (context.mounted) {
                        (context as Element?)?.markNeedsBuild();
                      }
                    },
                    replyInfo: item.basic?.replyInfo,
                    mentionItem: item.modules.moduleAuthor?.mentionItem,
                  ),
                ),
                icon: Icon(
                  mobile
                      ? Icons.repeat_rounded
                      : FontAwesomeIcons.shareFromSquare,
                  size: mobile ? 19 : 16,
                  color: outline,
                  semanticLabel: context.l10n.commonRepost,
                ),
                style: btnStyle,
                label: Text(
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  forward.count != null
                      ? NumUtils.numFormat(forward.count)
                      : context.l10n.commonRepost,
                ),
              );
            },
          ),
        ),
        Expanded(
          child: TextButton.icon(
            onPressed: () => PageUtils.pushDynDetail(
              item,
              isPush: true,
              viewComment: true,
            ),
            icon: Icon(
              mobile
                  ? Icons.chat_bubble_outline_rounded
                  : FontAwesomeIcons.comment,
              size: mobile ? 19 : 16,
              color: outline,
              semanticLabel: context.l10n.feedComment,
            ),
            style: btnStyle,
            label: Text(
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              comment.count != null
                  ? NumUtils.numFormat(comment.count)
                  : context.l10n.feedComment,
            ),
          ),
        ),
        Expanded(
          child: Builder(
            builder: (context) {
              final IconData icon;
              final Color color;
              final String label;
              if (like.status ?? false) {
                icon = mobile
                    ? Icons.thumb_up_rounded
                    : FontAwesomeIcons.solidThumbsUp;
                color = primary;
                label = context.l10n.commonLiked;
              } else {
                icon = mobile
                    ? Icons.thumb_up_outlined
                    : FontAwesomeIcons.thumbsUp;
                color = outline;
                label = context.l10n.commonLike;
              }
              final likeIcon = Icon(
                icon,
                size: mobile ? 19 : 16,
                color: color,
                semanticLabel: label,
              );
              return TextButton.icon(
                onPressed: () => RequestUtils.onLikeDynamic(
                  item,
                  like.status ?? false,
                  () {
                    if (context.mounted) {
                      (context as Element?)?.markNeedsBuild();
                    }
                  },
                ),
                icon: likeIcon,
                style: btnStyle,
                label: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 400),
                  transitionBuilder: (child, animation) =>
                      ScaleTransition(scale: animation, child: child),
                  child: Text(
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    like.count != null
                        ? NumUtils.numFormat(like.count)
                        : context.l10n.commonLike,
                    key: ValueKey<int?>(like.count),
                    style: TextStyle(
                      color: like.status == true ? primary : outline,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
