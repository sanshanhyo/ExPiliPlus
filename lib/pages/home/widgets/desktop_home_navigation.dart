import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/models/common/home_tab_type.dart';
import 'package:yuri/pages/follow/view.dart';
import 'package:yuri/pages/main/controller.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';

void openDesktopFollowing(BuildContext context) {
  final user = Accounts.main;
  if (!user.isLogin) {
    Get.toNamed('/loginPage');
    return;
  }
  if (StudioLayout.mobile) {
    FollowPage.toFollowPage(mid: user.mid);
    return;
  }
  showDesktopSidePanel(
    context,
    routeName: '/followPanel',
    builder: (_) => FollowPage(mid: user.mid),
  );
}

/// Prefer the existing tab (preserves scroll position). A hidden channel is
/// still a valid shortcut and opens in an isolated, dismissible panel.
void openDesktopHomeTab(
  BuildContext context,
  HomeTabType tab, {
  ValueChanged<int>? onDestinationSelected,
}) {
  final main = Get.find<MainController>();
  final homeIndex = main.navigationBars.indexOf(.home);
  if (homeIndex >= 0) {
    final home = main.homeController;
    final index = home.tabs.indexOf(tab);
    if (index >= 0) {
      if (onDestinationSelected != null) {
        onDestinationSelected(homeIndex);
      } else if (main.selectedIndex.value != homeIndex) {
        main.setIndex(homeIndex);
      }
      home.tabController.animateTo(index);
      return;
    }
  }
  if (StudioLayout.mobile) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(tab.localizedLabel(context.l10n))),
          body: tab.page,
        ),
      ),
    );
    return;
  }
  showDesktopSidePanel(
    context,
    routeName: '/desktopChannel/${tab.name}',
    halfWidth: true,
    builder: (context) => Scaffold(
      appBar: AppBar(
        leading: DesktopSidePanelScope.maybeOf(context)?.leading(context),
        title: Text(tab.localizedLabel(context.l10n)),
      ),
      body: tab.page,
    ),
  );
}
