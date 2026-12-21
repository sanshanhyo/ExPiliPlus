import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/pages/main/widgets/desktop_shortcut_help.dart';
import 'package:ex_piliplus/pages/member/view.dart';
import 'package:ex_piliplus/pages/video/member/view.dart';
import 'package:ex_piliplus/utils/desktop_chrome.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Keep the original GetX route (parameters, results and controller lifetime)
/// while switching from the compact upload list to the full profile.
class DesktopMemberRoute extends GetPageRoute<dynamic> {
  DesktopMemberRoute(GetPageRoute<dynamic> route, {this.fullscreen = false})
    : super(
        settings: route.settings,
        parameter: route.parameter,
        routeName: route.routeName,
        page: fullscreen ? route.page : () => const _MemberWindow(),
      );

  final bool fullscreen;

  @override
  bool get opaque => fullscreen;

  // A profile never zooms its source page, even with Material zoom enabled.
  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) => false;

  @override
  DelegatedTransitionBuilder? get delegatedTransition => null;

  @override
  Duration get transitionDuration => navigator == null
      ? DesktopMotion.enter
      : DesktopMotion.durationOf(navigator!.context);

  @override
  Duration get reverseTransitionDuration => navigator == null
      ? DesktopMotion.exit
      : DesktopMotion.durationOf(navigator!.context, DesktopMotion.exit);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(
    opacity: DesktopMotion.reduced(context)
        ? kAlwaysCompleteAnimation
        : animation.drive(CurveTween(curve: Curves.easeOutCubic)),
    child: child,
  );
}

class _MemberWindow extends StatefulWidget {
  const _MemberWindow();

  @override
  State<_MemberWindow> createState() => _MemberWindowState();
}

class _MemberWindowState extends State<_MemberWindow> {
  bool expanded = false;
  final parameters = Map<String, String?>.of(Get.parameters);

  void expand() {
    // Returning from a video or a nested profile can change GetX's global map.
    Get.parameters = parameters;
    setState(() => expanded = true);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: DesktopMotion.durationOf(context),
      switchInCurve: Curves.easeOutCubic,
      layoutBuilder: (current, previous) => Stack(
        fit: StackFit.expand,
        children: [
          for (final old in previous) IgnorePointer(child: old),
          ?current,
        ],
      ),
      // Keep the panel stationary until the full-size page covers it. Neither
      // tree sees intermediate widths, so cards and tabs never reflow.
      transitionBuilder: (child, animation) => child is MemberPage
          ? FadeTransition(opacity: animation, child: child)
          : child,
      child: expanded ? const MemberPage() : _panel(context),
    );
  }

  Widget _panel(BuildContext context) {
    final theme = Theme.of(context);
    final width = MediaQuery.widthOf(context);
    return Stack(
      children: [
        Positioned.fill(
          child: ModalBarrier(
            color: desktopPanelScrim(context),
            dismissible: true,
            semanticsLabel: MaterialLocalizations.of(context)
                .modalBarrierDismissLabel,
            onDismiss: () => Navigator.of(context).maybePop(),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: EdgeInsets.only(
              top: DesktopChrome.showWindowsCaption ? 32 : 0,
            ),
            child: Material(
              color: theme.colorScheme.surface,
              elevation: 8,
              clipBehavior: Clip.antiAlias,
              borderRadius: desktopPanelRadius,
              child: SizedBox(
                width: desktopPanelWidth(width, halfWidth: true),
                height: double.infinity,
                child: LayoutBuilder(
                  builder: (context, constraints) => MediaQuery(
                    data: MediaQuery.of(context)
                        .copyWith(size: constraints.biggest),
                    child: DesktopShortcutScope(
                      page: .sidePanel,
                      isVisible: () => !expanded,
                      child: HorizontalMemberPage.profile(
                        mid: int.tryParse(parameters['mid'] ?? '') ?? -1,
                        onExpand: expand,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
