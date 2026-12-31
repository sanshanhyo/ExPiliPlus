import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/models/common/nav_bar_config.dart';
import 'package:yuri/pages/main/controller.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/services/lua/lua_surface.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';

void openMobileShortcut(String id) {
  final route = switch (id) {
    'watchLater' => '/later',
    'history' => '/history',
    'favorites' => '/fav',
    'offline' => '/download',
    'settings' => '/setting',
    'messages' => '/whisper',
    'search' => '/search',
    'home' => '/home',
    'dynamics' => '/dynamics',
    _ => null,
  };
  if (route == null) return;
  final needsLogin = const {
    'watchLater',
    'history',
    'favorites',
    'messages',
  }.contains(id);
  Get.toNamed(needsLogin && !Accounts.main.isLogin ? '/loginPage' : route);
}

bool customNavigation(StudioLayout layout) =>
    layout.items(.sidebar) != null ||
    layout.size(.sidebar) != null ||
    layout.gap(.sidebar) != null;

/// One hit target with the same dimensions in the editor and on device.
Size mobileNavigationSlot(bool vertical, double extent, double gap) =>
    vertical ? Size(extent, 48 + gap) : Size(extent + gap, 48);

class MobileStudioNavigation extends StatelessWidget {
  const MobileStudioNavigation({
    super.key,
    required this.controller,
    required this.layout,
    this.vertical = false,
    this.leading,
    this.glass = false,
  });
  final MainController controller;
  final StudioLayout layout;
  final bool vertical;
  final Widget? leading;
  final bool glass;

  @override
  Widget build(BuildContext context) {
    final ids = layout.resolvedItems(.sidebar);
    final size = layout.size(.sidebar)?.toDouble() ?? 66;
    final gap = layout.gap(.sidebar)?.toDouble() ?? 20;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l = context.l10n;
    final labels = {
      'home': (Icons.home_outlined, l.navigationHome),
      'dynamics': (Icons.dynamic_feed_outlined, l.navigationFeed),
      'mine': (Icons.person_outline, l.navigationMe),
      'search': (Icons.search, l.commonSearch),
      'messages': (Icons.notifications_outlined, l.navigationMessages),
      'favorites': (Icons.star_border, l.memberTabFavorites),
      'watchLater': (Icons.watch_later_outlined, l.mineWatchLater),
      'offline': (Icons.download_outlined, l.mineDownloads),
      'settings': (Icons.settings_outlined, l.settingsTitle),
      'history': (Icons.history, l.mineWatchHistory),
    };
    final scripts = StudioArea.sidebar.scriptBlocks;
    Widget target(String id, NavigationBarType current) {
      final selected = current.name == id;
      final (icon, label) =
          labels[id] ?? (Icons.code_rounded, scripts[id] ?? id);
      final count = id == 'dynamics' ? controller.dynCount.value : 0;
      return SizedBox.fromSize(
        size: mobileNavigationSlot(vertical, size, gap),
        child: Center(
          child: IconButton(
            tooltip: label,
            isSelected: selected,
            style: IconButton.styleFrom(
              minimumSize: Size(size, 44),
              foregroundColor: selected
                  ? colors.onSurface
                  : colors.onSurfaceVariant,
              backgroundColor: selected
                  ? colors.onSurface.withValues(alpha: .09)
                  : null,
              shape: const StadiumBorder(),
            ),
            onPressed: () {
              final index = controller.navigationBars.indexWhere(
                (item) => item.name == id,
              );
              if (index >= 0) {
                controller.setIndex(index);
              } else if (id == 'mine') {
                controller.toMinePage();
              } else if (StudioLayout.isScript(id)) {
                openLuaPage(context, StudioLayout.scriptId(id));
              } else {
                openMobileShortcut(id);
              }
            },
            icon: Badge(
              isLabelVisible:
                  count > 0 && controller.dynamicBadgeMode != .hidden,
              label: controller.dynamicBadgeMode == .number
                  ? Text('$count')
                  : null,
              child: Icon(icon, size: 25),
            ),
          ),
        ),
      );
    }

    return Material(
      color: glass
          ? Colors.transparent
          : theme.scaffoldBackgroundColor.withValues(alpha: .94),
      child: SafeArea(
        top: vertical,
        bottom: !glass,
        left: vertical,
        right: false,
        child: Align(
          widthFactor: 1,
          heightFactor: vertical ? null : 1,
          alignment: vertical ? Alignment.topCenter : Alignment.center,
          child: SingleChildScrollView(
            primary: false,
            scrollDirection: vertical ? Axis.vertical : Axis.horizontal,
            child: Obx(() {
              final selected =
                  controller.navigationBars[controller.selectedIndex.value];
              return Flex(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                direction: vertical ? Axis.vertical : Axis.horizontal,
                children: [
                  if (vertical && leading != null)
                    SizedBox(
                      width: size,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: leading,
                      ),
                    ),
                  for (final id in ids) target(id, selected),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }
}
