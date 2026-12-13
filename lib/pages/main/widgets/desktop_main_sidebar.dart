import 'dart:async' show unawaited;

import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/models/common/nav_bar_config.dart';
import 'package:ex_piliplus/pages/home/view.dart' show msgBadge, userAvatar;
import 'package:ex_piliplus/pages/later/widgets/desktop_watch_later_panel.dart';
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
  late final _watchLaterPreference = GStorage.setting.watch(
    key: SettingBoxKey.showDesktopWatchLaterShortcut,
  );

  @override
  Widget build(BuildContext context) {
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final controller = widget.controller;
    return SizedBox(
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
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Obx(() {
                  final selectedIndex = controller.selectedIndex.value;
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
                              widget.onSearch ?? () => Get.toNamed('/search'),
                          icon: const Icon(Icons.search_outlined),
                        ),
                    ],
                  );
                }),
              ),
            ),
            StreamBuilder(
              stream: _watchLaterPreference,
              builder: (context, _) => Pref.showDesktopWatchLaterShortcut
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: IconButton(
                        tooltip: l10n.mineWatchLater,
                        onPressed: () => showDesktopWatchLaterPanel(context),
                        icon: const Icon(Icons.watch_later_outlined),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            msgBadge(
              controller,
              l10n,
              onOpen: () => unawaited(
                showDesktopSidePanel(
                  context,
                  routeName: '/whisperPanel',
                  builder: (_) => const WhisperPage(),
                ),
              ),
            ),
            const SizedBox(height: 8),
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
