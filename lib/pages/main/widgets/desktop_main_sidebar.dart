import 'dart:ui' show ImageFilter;

import 'package:ex_piliplus/models/common/desktop_sidebar_shortcut.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/models/common/nav_bar_config.dart';
import 'package:ex_piliplus/pages/home/view.dart' show msgBadge, userAvatar;
import 'package:ex_piliplus/pages/main/widgets/desktop_account_menu_actions.dart';
import 'package:ex_piliplus/pages/main/controller.dart';
import 'package:ex_piliplus/pages/main/widgets/desktop_account_menu.dart';
import 'package:ex_piliplus/pages/whisper/view.dart';
import 'package:ex_piliplus/utils/desktop_chrome.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class DesktopMainSidebar extends StatefulWidget {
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
  State<DesktopMainSidebar> createState() => _DesktopMainSidebarState();
}

class _DesktopMainSidebarState extends State<DesktopMainSidebar> {
  late final _shortcutPreference = GStorage.setting.watch().where(
    (event) =>
        event.key == SettingBoxKey.desktopSidebarShortcuts ||
        event.key == SettingBoxKey.showDesktopWatchLaterShortcut,
  );

  @override
  Widget build(BuildContext context) {
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final controller = widget.controller;
    return _SidebarGlass(
      width: DesktopChrome.sideBarWidth + viewPadding.left,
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
                                      selected:
                                          widget.highlightCurrentDestination &&
                                          selectedIndex == index,
                                    ),
                                  ),
                                if (!controller.hasHome)
                                  IconButton(
                                    tooltip: l10n.commonSearch,
                                    onPressed:
                                        widget.onSearch ??
                                        () => Get.toNamed('/search'),
                                    icon: const Icon(Icons.search_outlined),
                                  ),
                              ],
                            );
                          }),
                        ),
                        StreamBuilder(
                          stream: _shortcutPreference,
                          builder: (context, _) => Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final shortcut
                                  in Pref.desktopSidebarShortcuts)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: _shortcut(context, shortcut),
                                ),
                            ],
                          ),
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

  Widget _shortcut(BuildContext context, DesktopSidebarShortcut shortcut) {
    Widget button(IconData icon, DesktopAccountMenuAction action) => IconButton(
      tooltip: shortcut.localizedLabel(context.l10n),
      onPressed: () => DesktopAccountMenuActions.invoke(context, action),
      icon: Icon(icon),
    );
    return switch (shortcut) {
      .watchLater => button(Icons.watch_later_outlined, .watchLater),
      .history => button(Icons.history_rounded, .history),
      .favorites => button(Icons.star_border_rounded, .favorites),
      .offline => button(Icons.download_outlined, .offline),
      .messages => msgBadge(
        widget.controller,
        context.l10n,
        onOpen: () => showDesktopSidePanel(
          context,
          routeName: '/whisperPanel',
          builder: (_) => const WhisperPage(),
        ),
      ),
    };
  }

  Widget _desktopDestination(
    BuildContext context,
    int index, {
    required bool selected,
  }) {
    final controller = widget.controller;
    final destination = controller.navigationBars[index];
    final colorScheme = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      child: IconButton(
        tooltip: destination.localizedLabel(context.l10n),
        onPressed: () =>
            (widget.onDestinationSelected ?? controller.setIndex)(index),
        style: IconButton.styleFrom(
          fixedSize: const Size(44, 44),
          foregroundColor: selected
              ? colorScheme.onSecondaryContainer
              : colorScheme.onSurfaceVariant,
          backgroundColor: selected ? colorScheme.secondaryContainer : null,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
        ),
        icon: mainDestinationIcon(
          controller,
          type: destination,
          selected: selected,
        ),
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
