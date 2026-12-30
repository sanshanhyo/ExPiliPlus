import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/common/widgets/glass_motion.dart';
import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/common/widgets/visual_effects.dart';
import 'package:yuri/models/prediction/prediction_snapshot.dart';
import 'package:yuri/pages/prediction/option_style.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

PreferredSizeWidget predictionBar({
  required BuildContext context,
  required Widget title,
  required List<Widget> actions,
}) {
  if (!PlatformUtils.isMobile) {
    return AppBar(
      leading: DesktopSidePanelScope.maybeOf(context)?.leading(context),
      title: title,
      actions: actions,
    );
  }
  return LibraryAppBar(
    title: title,
    actions: [
      Padding(
        padding: const EdgeInsetsDirectional.only(end: 12),
        child: Builder(
          builder: (context) => Material(
            color: ColorScheme.of(context).onSurface.withValues(alpha: .06),
            shape: const StadiumBorder(),
            child: Row(mainAxisSize: MainAxisSize.min, children: actions),
          ),
        ),
      ),
    ],
  );
}

/// These cards are drawn on a solid canvas. Tint them without filtering
/// every scrolling row independently.
class MobilePredictionCard extends StatelessWidget {
  const MobilePredictionCard({
    super.key,
    required this.item,
    this.onOpen,
  });
  final PredictionItem item;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = context.l10n;
    final titleOnly = onOpen == null;
    final highest = item.options.fold<double>(
      0,
      (value, item) => item.percent > value ? item.percent : value,
    );
    final tint =
        VisualEffects.of(context).glass && !MediaQuery.highContrastOf(context);
    return Material(
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: .5),
          width: .75,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: tint
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    scheme.primary.withValues(alpha: titleOnly ? .13 : .075),
                    scheme.surfaceContainerHighest.withValues(alpha: .06),
                  ],
                )
              : null,
        ),
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (item.status.isNotEmpty || !titleOnly)
                  Row(
                    children: [
                      if (item.status.isNotEmpty)
                        Flexible(
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                              color: scheme.primary.withValues(alpha: .10),
                              shape: const StadiumBorder(),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 5,
                              ),
                              child: Text(
                                item.status,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: scheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (!titleOnly) ...[
                        const Spacer(),
                        Tooltip(
                          message: l10n.predictionFormOpenDetail,
                          child: Icon(
                            Icons.chevron_right_rounded,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                const SizedBox(height: 10),
                Text(
                  item.title,
                  style:
                      (titleOnly
                              ? theme.textTheme.titleLarge
                              : theme.textTheme.titleMedium)
                          ?.copyWith(
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                ),
                if (item.metadata.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    item.metadata,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if (!titleOnly) ...[
                  for (final option in item.options)
                    _OptionBar(option: option, highest: highest),
                  if (item.hasMoreOptions)
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Text(
                        l10n.predictionSquareMoreOptions,
                        style: theme.textTheme.labelMedium,
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OptionBar extends StatelessWidget {
  const _OptionBar({required this.option, required this.highest});
  final PredictionOption option;
  final double highest;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = predictionOptionColor(
      option.percent,
      highest,
      theme.brightness,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        children: [
          Row(
            children: [
              if (option.isCorrect) ...[
                Icon(
                  Icons.check_circle_outline_rounded,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(option.label, style: theme.textTheme.bodyMedium),
              ),
              const SizedBox(width: 8),
              Text(
                formatPredictionPercent(option.percent),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          GlassProgress(value: option.percent / 100, color: color, height: 6),
        ],
      ),
    );
  }
}
