import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/common/widgets/desktop_motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/utils/platform_utils.dart';

class PublishRoute<T> extends PopupRoute<T> {
  PublishRoute({
    required this.pageBuilder,
    this.barrierDismissible = true,
    this.barrierLabel,
    this.barrierColor = const Color(0x80000000),
    this._transitionDuration,
    this._transitionBuilder,
    super.settings,
  });

  final RoutePageBuilder pageBuilder;

  @override
  final bool barrierDismissible;

  @override
  final String? barrierLabel;

  @override
  final Color barrierColor;

  final Duration? _transitionDuration;

  @override
  Duration get transitionDuration => PlatformUtils.isDesktop
      ? _desktopDuration(_transitionDuration ?? DesktopMotion.enter)
      : MobilePageRoute.motionDuration(
          navigator?.context,
          _transitionDuration?.inMilliseconds ?? 500,
        );

  @override
  Duration get reverseTransitionDuration => PlatformUtils.isDesktop
      ? _desktopDuration(DesktopMotion.exit)
      : transitionDuration;

  @override
  Curve get barrierCurve =>
      PlatformUtils.isDesktop ? DesktopMotion.curve : super.barrierCurve;

  Duration _desktopDuration(Duration duration) {
    final context = navigator?.context;
    return context == null
        ? duration
        : DesktopMotion.durationOf(context, duration);
  }

  final RouteTransitionsBuilder? _transitionBuilder;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      child: pageBuilder(context, animation, secondaryAnimation),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (_transitionBuilder != null) {
      return _transitionBuilder(context, animation, secondaryAnimation, child);
    }
    if (PlatformUtils.isDesktop) {
      return DesktopMotion.transition(
        context,
        animation,
        child,
        alignment: Alignment.bottomCenter,
        offset: const Offset(0, 12),
      );
    }
    return SlideTransition(
      position: animation.drive(
        Tween<Offset>(
          begin: const Offset(0.0, 1.0),
          end: Offset.zero,
        ),
      ),
      child: child,
    );
  }
}
