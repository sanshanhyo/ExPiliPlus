import 'dart:math' as math;

import 'package:yuri/common/skeleton/video_card_h.dart';
import 'package:yuri/models/search/result.dart';
import 'package:yuri/pages/rcmd/widgets/desktop_feed_layout.dart';
import 'package:yuri/pages/rcmd/widgets/desktop_video_card.dart';
import 'package:yuri/pages/search_panel/video/desktop_preferences.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:material_ui/material_ui.dart';

class DesktopSearchVideoResults extends StatelessWidget {
  const DesktopSearchVideoResults({
    super.key,
    this.items,
    this.onLoadMore,
    this.onRemove,
  });

  final List<SearchVideoItemModel>? items;
  final VoidCallback? onLoadMore;
  final ValueChanged<SearchVideoItemModel>? onRemove;

  @override
  Widget build(BuildContext context) {
    final list = items;
    final textScaler = MediaQuery.textScalerOf(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        DesktopSearchPreferences.instance,
        StudioLayout.listenable,
      ]),
      builder: (context, _) {
        final display = DesktopSearchPreferences.instance.value;
        Widget buildCard(int index) {
          if (list == null) {
            return display.list
                ? const VideoCardHSkeleton()
                : const DesktopStudioCardSkeleton();
          }
          final item = list[index];
          if (index == list.length - 1) onLoadMore?.call();
          return DesktopVideoCard(
            key: ObjectKey(item),
            videoItem: item,
            listLayout: display.list,
            onRemove: onRemove == null ? null : () => onRemove!(item),
          );
        }

        return SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          sliver: display.list
              ? SliverList.separated(
                  itemCount: list?.length ?? 5,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 12),
                  itemBuilder: (context, index) => Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 970),
                      child: list == null
                          ? SizedBox(
                              height: textScaler.scale(105),
                              child: buildCard(index),
                            )
                          : buildCard(index),
                    ),
                  ),
                )
              : SliverLayoutBuilder(
                  builder: (context, constraints) {
                    final geometry = DesktopFeedGeometry(
                      studio: StudioLayout.current,
                      width: constraints.crossAxisExtent,
                      cardWidth: display.density.cardWidth,
                      textScaler: textScaler,
                    );
                    return SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: geometry.columns,
                        mainAxisExtent: geometry.itemExtent,
                        crossAxisSpacing: DesktopFeedLayout.spacing,
                        mainAxisSpacing: DesktopFeedLayout.spacing,
                      ),
                      itemCount:
                          list?.length ?? math.max(geometry.columns * 3, 6),
                      itemBuilder: (context, index) => buildCard(index),
                    );
                  },
                ),
        );
      },
    );
  }
}
