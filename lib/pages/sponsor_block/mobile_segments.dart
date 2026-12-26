import 'package:ex_piliplus/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:ex_piliplus/models/common/sponsor_block/segment_model.dart';
import 'package:ex_piliplus/models/common/sponsor_block/skip_type.dart';
import 'package:ex_piliplus/utils/duration_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

class MobileSegmentSheet extends StatelessWidget {
  const MobileSegmentSheet({
    super.key,
    required this.durationMs,
    required this.entries,
    required this.color,
    required this.onSeek,
    required this.onSkip,
    required this.onVote,
  });
  final int durationMs;
  final List<SegmentModel> entries;
  final Color Function(SegmentModel) color;
  final ValueChanged<SegmentModel> onSeek, onSkip;
  final ValueChanged<SegmentModel>? onVote;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n,
        theme = Theme.of(context),
        colors = theme.colorScheme;
    String time(int ms) => DurationUtils.formatDuration(ms / 1000);
    void closeAnd(ValueChanged<SegmentModel> action, SegmentModel item) {
      Navigator.of(context).pop();
      action(item);
    }

    return SafeArea(
      top: false,
      child: FractionallySizedBox(
        heightFactor: .75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l.sponsorBlockTitle,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const CloseButton(),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 22),
                children: [
                  if (durationMs > 0) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: ColoredBox(
                        color: colors.onSurface.withValues(alpha: .10),
                        child: SegmentProgressBar(
                          height: 8,
                          segments: [
                            for (final e in entries)
                              if (e.segment.$2 <= durationMs)
                                Segment(
                                  start: e.segment.$1 / durationMs,
                                  end: e.segment.$2 / durationMs,
                                  color: color(e),
                                ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [Text(time(0)), Text(time(durationMs))],
                    ),
                    const SizedBox(height: 14),
                  ],
                  for (final item in entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Material(
                        borderRadius: BorderRadius.circular(18),
                        clipBehavior: Clip.antiAlias,
                        color: colors.surface.withValues(alpha: .68),
                        child: ListTile(
                          contentPadding: const EdgeInsets.fromLTRB(
                            12,
                            5,
                            6,
                            5,
                          ),
                          minLeadingWidth: 10,
                          horizontalTitleGap: 10,
                          leading: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: color(item),
                              shape: BoxShape.circle,
                            ),
                          ),
                          title: Text(
                            item.segmentType.localizedTitle(l),
                            style: theme.textTheme.titleSmall,
                          ),
                          subtitle: Text(
                            [
                              l.sponsorBlockSegmentRange(
                                time(item.segment.$1),
                                time(item.segment.$2),
                              ),
                              if (item.isLocal) l.settingsBiliSmartSkip,
                              item.skipType.localizedLabel(l),
                            ].join('  '),
                          ),
                          onTap: item.canSeek && item.segment.$2 > 0
                              ? () => closeAnd(onSeek, item)
                              : null,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (item.canSeek && item.segment.$2 != 0)
                                IconButton(
                                  tooltip: item.skipType == SkipType.showOnly
                                      ? l.sponsorBlockJumpToSegment
                                      : l.sponsorBlockSkipSegment,
                                  onPressed: () => closeAnd(
                                    item.skipType == SkipType.showOnly
                                        ? onSeek
                                        : onSkip,
                                    item,
                                  ),
                                  icon: Icon(
                                    item.skipType == SkipType.showOnly
                                        ? Icons.my_location_rounded
                                        : MdiIcons.debugStepOver,
                                    size: 20,
                                  ),
                                ),
                              if (!item.isLocal && onVote != null)
                                IconButton(
                                  tooltip: l.commonVote,
                                  icon: const Icon(Icons.more_horiz_rounded),
                                  onPressed: () => closeAnd(onVote!, item),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
