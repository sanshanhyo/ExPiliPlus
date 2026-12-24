import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/models/common/rank_type.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';

class DiscoveryShortcuts extends StatelessWidget {
  const DiscoveryShortcuts({
    super.key,
    required this.openRank,
    required this.openWeekly,
    required this.openEssentials,
  });

  final VoidCallback openRank, openWeekly, openEssentials;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final palette = ColorScheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
      child: GlassSurface(
        level: GlassLevel.light,
        radius: 20,
        child: Material(
          type: MaterialType.transparency,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, entry) in [
                  (
                    Icons.leaderboard_rounded,
                    l.homeRankings,
                    openRank,
                    const Color(0xffed7450),
                  ),
                  (
                    Icons.calendar_today_rounded,
                    l.homeWeeklyMustWatch,
                    openWeekly,
                    const Color(0xff528add),
                  ),
                  (
                    Icons.workspace_premium_rounded,
                    l.homeEssentialVideos,
                    openEssentials,
                    const Color(0xffb37ae4),
                  ),
                ].indexed) ...[
                  if (i > 0)
                    VerticalDivider(
                      indent: 16,
                      endIndent: 16,
                      width: 1,
                      color: palette.outlineVariant.withValues(alpha: .45),
                    ),
                  Expanded(
                    child: InkWell(
                      onTap: entry.$3,
                      borderRadius: BorderRadius.circular(18),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 3,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: 5,
                          children: [
                            DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    entry.$4.withValues(alpha: .28),
                                    entry.$4.withValues(alpha: .08),
                                  ],
                                ),
                                border: Border.all(
                                  color: entry.$4.withValues(alpha: .24),
                                  width: .6,
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(7),
                                child: Icon(
                                  entry.$1,
                                  size: 21,
                                  color: Color.lerp(
                                    entry.$4,
                                    palette.onSurface,
                                    .19,
                                  ),
                                ),
                              ),
                            ),
                            Text(
                              entry.$2,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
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

class DiscoveryCategories extends StatelessWidget {
  const DiscoveryCategories({
    super.key,
    required this.controller,
    required this.onTap,
  });
  final TabController controller;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 3, 4, 2),
      child: Row(
        children: [
          Expanded(
            child: GlassSurface(
              level: GlassLevel.light,
              radius: 22,
              padding: const EdgeInsets.all(3),
              child: SizedBox(
                height:
                    MediaQuery.textScalerOf(context)
                        .scale(14)
                        .clamp(16.0, 36.0) +
                    20,
                child: TabBar(
                  controller: controller,
                  onTap: onTap,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  dividerHeight: 0,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 14),
                  labelColor: colors.onSecondaryContainer,
                  labelStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                  unselectedLabelColor: colors.onSurfaceVariant,
                  indicatorSize: TabBarIndicatorSize.tab,
                  splashBorderRadius: BorderRadius.circular(22),
                  indicator: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    color: colors.secondaryContainer,
                  ),
                  tabs: [
                    for (final type in RankType.values)
                      Tab(text: type.localizedLabel(l)),
                  ],
                ),
              ),
            ),
          ),
          glassPopupButton<int>(
            tooltip: l.navigationCategories,
            icon: const Icon(Icons.expand_more_rounded),
            onSelected: (index) {
              controller.animateTo(index);
              onTap(index);
            },
            itemBuilder: (_) => [
              for (final type in RankType.values)
                PopupMenuItem(
                  value: type.index,
                  child: Row(
                    children: [
                      Expanded(child: Text(type.localizedLabel(l))),
                      if (type.index == controller.index)
                        Icon(
                          Icons.check_rounded,
                          color: colors.primary,
                          size: 20,
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Place the ordinal beside the cover so paid badges and duration remain visible.
class DiscoveryRank extends StatelessWidget {
  const DiscoveryRank({super.key, required this.position, required this.child});
  final int position;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = ColorScheme.of(context);
    final accent = switch (position) {
      1 => const Color(0xffec5454),
      2 => const Color(0xffed8838),
      3 => const Color(0xffd4a121),
      _ => null,
    };
    return Row(
      children: [
        SizedBox(
          width: 29,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$position',
              style: TextStyle(
                fontSize: accent == null ? 15 : 21,
                fontWeight: FontWeight.w800,
                fontStyle: FontStyle.italic,
                color: accent == null
                    ? palette.onSurfaceVariant
                    : Color.lerp(accent, palette.onSurface, .18),
              ),
            ),
          ),
        ),
        const SizedBox(width: 7),
        Expanded(child: child),
      ],
    );
  }
}

/// Preserve the original configurable grid on larger displays.
class DiscoveryFeed extends StatelessWidget {
  const DiscoveryFeed({
    super.key,
    required this.gridDelegate,
    required this.itemCount,
    required this.itemBuilder,
  });

  final SliverGridDelegate gridDelegate;
  final int itemCount;
  final Widget Function(BuildContext, int, LibraryLayout?) itemBuilder;

  @override
  Widget build(BuildContext context) {
    if (PlatformUtils.isMobile && MediaQuery.sizeOf(context).width < 600) {
      return LibrarySliver(
        layout: LibraryLayout.list,
        itemCount: itemCount,
        itemBuilder: (context, index) =>
            itemBuilder(context, index, LibraryLayout.list),
      );
    }
    return SliverGrid.builder(
      gridDelegate: gridDelegate,
      itemCount: itemCount,
      itemBuilder: (context, index) => itemBuilder(context, index, null),
    );
  }
}
