import 'dart:ui' show ImageFilter;

import 'package:yuri/models/common/desktop_sidebar_shortcut.dart';
import 'package:yuri/models/common/home_tab_type.dart';
import 'package:yuri/pages/home/widgets/desktop_home_navigation.dart';
import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/models/common/nav_bar_config.dart';
import 'package:yuri/pages/home/view.dart' show msgBadge, userAvatar;
import 'package:yuri/pages/main/widgets/desktop_account_menu_actions.dart';
import 'package:yuri/pages/main/controller.dart';
import 'package:yuri/pages/main/widgets/desktop_account_menu.dart';
import 'package:yuri/pages/whisper/view.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/services/lua/lua_surface.dart';
import 'package:yuri/utils/desktop_chrome.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class DesktopMainSidebar extends StatelessWidget {
  const DesktopMainSidebar({
    super.key,
    required this.controller,
    this.onDestinationSelected,
    this.onSearch,
    this.highlightCurrentDestination = true,
  });

  final MainController controller;
  final ValueChanged<int>? onDestinationSelected;
  final VoidCallback? onSearch;
  final bool highlightCurrentDestination;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: StudioLayout.listenable,
    builder: (context, layout, _) => _sidebar(context, layout),
  );

  Widget _sidebar(BuildContext context, StudioLayout layout) {
    final width =
        layout.size(StudioArea.sidebar)?.toDouble() ??
        DesktopChrome.sideBarWidth;
    final showLabels = width >= 88;
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final shortcuts = layout.resolvedItems(StudioArea.sidebar);
    final pages = StudioArea.sidebar.scriptBlocks;
    return _SidebarGlass(
      width: width + viewPadding.left,
      child: Padding(
        padding: EdgeInsets.only(
          left: viewPadding.left,
          top: DesktopChrome.sideBarTopInset,
          bottom: viewPadding.bottom + 10,
        ),
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Obx(() {
                            final selectedIndex =
                                controller.selectedIndex.value;
                            return Column(
                              children: [
                                for (
                                  var index = 0;
                                  index < controller.navigationBars.length;
                                  index++
                                )
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: _desktopDestination(
                                      context,
                                      index,
                                      showLabel: showLabels,
                                      selected:
                                          highlightCurrentDestination &&
                                          selectedIndex == index,
                                    ),
                                  ),
                                if (!controller.hasHome &&
                                    !shortcuts.contains('search'))
                                  IconButton(
                                    tooltip: l10n.commonSearch,
                                    onPressed:
                                        onSearch ??
                                        () => Get.toNamed('/search'),
                                    icon: const Icon(Icons.search_outlined),
                                  ),
                              ],
                            );
                          }),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final id in shortcuts)
                              Padding(
                                key: ValueKey(id),
                                padding: EdgeInsets.only(
                                  bottom:
                                      layout
                                          .gap(StudioArea.sidebar)
                                          ?.toDouble() ??
                                      8,
                                ),
                                child: switch (StudioLayout.kind(id)) {
                                  'gap' => const SizedBox(height: 20),
                                  'divider' => const Divider(
                                    height: 8,
                                    indent: 12,
                                    endIndent: 12,
                                  ),
                                  final name when StudioLayout.isScript(name) =>
                                    _scriptPage(
                                      context,
                                      name,
                                      pages[name],
                                      showLabels,
                                    ),
                                  final name => _shortcut(
                                    context,
                                    DesktopSidebarShortcut.values.byName(
                                      name,
                                    ),
                                    showLabels,
                                  ),
                                },
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              height: 44,
              child: Center(
                child: DesktopAccountMenuAnchor(
                  childBuilder: (context, onPressed) => Tooltip(
                    message: l10n.navigationMe,
                    child: userAvatar(
                      theme: theme,
                      mainController: controller,
                      l10n: l10n,
                      onPressed: onPressed,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _scriptPage(
    BuildContext context,
    String slot,
    String? title,
    bool showLabel,
  ) {
    if (title == null) return const SizedBox.shrink();
    void open() => openLuaPage(context, StudioLayout.scriptId(slot));
    const icon = Icon(Icons.extension_outlined);
    return showLabel
        ? TextButton(onPressed: open, child: _labeled(context, icon, title))
        : IconButton(onPressed: open, tooltip: title, icon: icon);
  }

  Widget _shortcut(
    BuildContext context,
    DesktopSidebarShortcut shortcut,
    bool showLabel,
  ) {
    final label = shortcut.localizedLabel(context.l10n);
    Widget link(IconData icon, VoidCallback open) {
      if (showLabel) {
        return TextButton(
          onPressed: open,
          child: _labeled(context, Icon(icon), label),
        );
      }
      return IconButton(tooltip: label, onPressed: open, icon: Icon(icon));
    }

    Widget button(IconData icon, DesktopAccountMenuAction action) =>
        link(icon, () => DesktopAccountMenuActions.invoke(context, action));
    Widget channel(IconData icon, HomeTabType tab) => link(
      icon,
      () => openDesktopHomeTab(
        context,
        tab,
        onDestinationSelected: onDestinationSelected,
      ),
    );

    return switch (shortcut) {
      .search => link(
        Icons.search_outlined,
        onSearch ?? () => Get.toNamed('/search'),
      ),
      .subscription => button(Icons.subscriptions_outlined, .subscription),
      .comments => button(Icons.chat_bubble_outline, .comments),
      .prediction => button(Icons.insights_outlined, .prediction),
      .following => link(
        Icons.people_outline,
        () => openDesktopFollowing(context),
      ),
      .settings => button(Icons.settings_outlined, .settings),
      .hot => channel(Icons.local_fire_department_outlined, .hot),
      .live => channel(Icons.live_tv_outlined, .live),
      .ranking => channel(Icons.leaderboard_outlined, .rank),
      .bangumi => channel(Icons.movie_outlined, .bangumi),
      .watchLater => button(Icons.watch_later_outlined, .watchLater),
      .history => button(Icons.history_rounded, .history),
      .favorites => button(Icons.star_border_rounded, .favorites),
      .offline => button(Icons.download_outlined, .offline),
      .messages => msgBadge(
        controller,
        context.l10n,
        labeledIcon: showLabel
            ? (icon) => _labeled(context, icon, label)
            : null,
        onOpen: () => showDesktopSidePanel(
          context,
          routeName: '/whisperPanel',
          builder: (_) => const WhisperPage(),
        ),
      ),
    };
  }

  Widget _labeled(BuildContext context, Widget icon, String label) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      icon,
      const SizedBox(height: 3),
      Text(
        label,
        style: Theme.of(context).textTheme.labelSmall,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ],
  );

  Widget _desktopDestination(
    BuildContext context,
    int index, {
    required bool selected,
    required bool showLabel,
  }) {
    final destination = controller.navigationBars[index];
    final colorScheme = Theme.of(context).colorScheme;
    final name = destination.localizedLabel(context.l10n);
    void open() => (onDestinationSelected ?? controller.setIndex)(index);
    final icon = mainDestinationIcon(
      controller,
      type: destination,
      selected: selected,
    );
    final style = IconButton.styleFrom(
      fixedSize: showLabel ? null : const Size(44, 44),
      foregroundColor: selected
          ? colorScheme.onSecondaryContainer
          : colorScheme.onSurfaceVariant,
      backgroundColor: selected ? colorScheme.secondaryContainer : null,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
    );
    return Semantics(
      selected: selected,
      child: showLabel
          ? TextButton(
              onPressed: open,
              style: style,
              child: _labeled(context, icon, name),
            )
          : IconButton(
              tooltip: name,
              onPressed: open,
              style: style,
              icon: icon,
            ),
    );
  }
}

Widget mainDestinationIcon(
  MainController controller, {
  required NavigationBarType type,
  bool selected = false,
}) {
  final icon = selected ? type.selectIcon : type.icon;
  return type == .dynamics
      ? Obx(() {
          final count = controller.dynCount.value;
          return Badge(
            isLabelVisible: count > 0,
            label: controller.dynamicBadgeMode == .number
                ? Text(count.toString())
                : null,
            padding: const .symmetric(horizontal: 6),
            child: icon,
          );
        })
      : icon;
}

// Both the main and search layouts reserve a separate column for the rail.
// Blur a stationary layer of theme colours behind the glass so scrolling
// neighbouring pages never forces a full-height backdrop blur.
class _SidebarGlass extends StatelessWidget {
  const _SidebarGlass({required this.width, required this.child});

  final double width;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    return SizedBox(
      width: width,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: colors.surface),
                  ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 48),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          top: -40,
                          left: -48,
                          child: _glow(colors.primary),
                        ),
                        Positioned(
                          bottom: 12,
                          right: -64,
                          child: _glow(colors.tertiary),
                        ),
                      ],
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          colors.surfaceContainerHigh.withValues(alpha: .86),
                          colors.surfaceContainerLow.withValues(alpha: .93),
                          colors.surfaceContainer.withValues(alpha: .88),
                        ],
                      ),
                      border: Border(
                        right: BorderSide(
                          color: Colors.white.withValues(
                            alpha: dark ? .08 : .52,
                          ),
                          width: 0,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Material(type: MaterialType.transparency, child: child),
        ],
      ),
    );
  }

  Widget _glow(Color color) => DecoratedBox(
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    child: const SizedBox.square(dimension: 148),
  );
}
