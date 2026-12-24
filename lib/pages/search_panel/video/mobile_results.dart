import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/common/widgets/video_card/video_card_h.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/models/common/search/video_search_type.dart';
import 'package:ex_piliplus/models/search/result.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/grid.dart' show Grid;
import 'package:material_ui/material_ui.dart';

class MobileVideoOrderBar extends StatelessWidget {
  const MobileVideoOrderBar({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final ArchiveFilterType selected;
  final ValueChanged<ArchiveFilterType> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : VisualEffects.of(context).duration(160);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      child: Row(
        spacing: 6,
        children: [
          for (final order in ArchiveFilterType.values)
            Semantics(
              button: true,
              selected: selected == order,
              child: InkWell(
                borderRadius: BorderRadius.circular(30),
                onTap: () {
                  if (selected != order) onChanged(order);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: AnimatedContainer(
                    duration: duration,
                    curve: Curves.easeOut,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(30),
                      color: selected == order
                          ? scheme.primary.withValues(alpha: .13)
                          : scheme.onSurface.withValues(alpha: .048),
                      border: Border.all(
                        width: .7,
                        color: selected == order
                            ? scheme.primary.withValues(alpha: .18)
                            : Colors.transparent,
                      ),
                    ),
                    child: Text(
                      order.localizedLabel(context.l10n),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: selected == order
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class MobileVideoResults extends StatelessWidget {
  const MobileVideoResults({
    super.key,
    required this.items,
    required this.onLoadMore,
    required this.onRemove,
  });

  final List<SearchVideoItemModel> items;
  final VoidCallback onLoadMore;
  final ValueChanged<SearchVideoItemModel> onRemove;

  @override
  Widget build(BuildContext context) {
    final highlight = TextStyle(
      color: ColorScheme.of(context).primary,
      fontWeight: FontWeight.w700,
    );
    Widget card(int index) {
      final video = items[index];
      if (index == items.length - 1) onLoadMore();
      return VideoCardH(
        key: ObjectKey(video),
        videoItem: video,
        libraryLayout: LibraryLayout.list,
        libraryTitle: video.titleList?.any((run) => run.isEm) == true
            ? Text.rich(
                TextSpan(
                  children: [
                    for (final run in video.titleList!)
                      TextSpan(
                        text: run.text,
                        style: run.isEm ? highlight : null,
                      ),
                  ],
                ),
              )
            : null,
        onRemove: () => onRemove(video),
      );
    }

    // Size each row from its text instead of clipping a fixed-height grid at
    // accessibility font sizes. Keep the user's existing wide-screen density.
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent;
        final columns = math.max(
          1,
          math.min(
            (width / (Grid.smallCardWidth * 2)).ceil(),
            (width / 300).floor(),
          ),
        );
        return SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          sliver: SliverList.builder(
            itemCount: (items.length / columns).ceil(),
            itemBuilder: (context, row) {
              if (columns == 1) return card(row);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 20,
                children: [
                  for (int i = row * columns; i < (row + 1) * columns; i++)
                    Expanded(
                      child: i < items.length ? card(i) : const SizedBox(),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
