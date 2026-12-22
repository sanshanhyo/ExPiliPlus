import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoRouteTransitionMixin;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Route arguments that identify a shared source and destination.
abstract interface class SharedElementFlight {}

/// Keep GetX bindings and route observers, including for the initial page.
class MobilePageRoute<T> extends GetPageRoute<T> {
  MobilePageRoute.from(GetPageRoute<T> route)
    : super(
        settings: route.settings,
        parameter: route.parameter,
        barrierDismissible: route.barrierDismissible,
        barrierColor: route.barrierColor,
        binding: route.binding,
        bindings: route.bindings,
        routeName: route.routeName,
        page: route.page,
        barrierLabel: route.barrierLabel,
        maintainState: route.maintainState,
        middlewares: route.middlewares,
      );

  bool get _shared {
    final args = settings.arguments;
    return args is SharedElementFlight ||
        (args is Map && args['coverFlight'] != null);
  }

  bool get _reduced =>
      Get.defaultTransition == Transition.noTransition ||
      WidgetsBinding
          .instance
          .platformDispatcher
          .accessibilityFeatures
          .disableAnimations;

  @override
  Duration get transitionDuration {
    if (_reduced) return Duration.zero;
    if (Get.defaultTransition != Transition.native) {
      return super.transitionDuration;
    }
    return Duration(milliseconds: _shared ? 340 : 270);
  }

  @override
  Duration get reverseTransitionDuration {
    if (_reduced) return Duration.zero;
    if (Get.defaultTransition != Transition.native) {
      return super.reverseTransitionDuration;
    }
    return Duration(milliseconds: _shared ? 280 : 230);
  }

  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) {
    if (Get.defaultTransition == Transition.native &&
        nextRoute is MobilePageRoute) {
      // Keep the source stationary under a flying cover or search field.
      return !nextRoute._shared && !nextRoute.fullscreenDialog;
    }
    return super.canTransitionTo(nextRoute);
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final reduced = _reduced || MediaQuery.disableAnimationsOf(context);
    if (Get.defaultTransition != Transition.native) {
      return reduced
          ? child
          : super.buildTransitions(
              context,
              animation,
              secondaryAnimation,
              child,
            );
    }
    // Keep the edge recognizer installed for both shared and standard pages.
    // The route's real animation still drives the Hero overlay and back drag.
    return CupertinoRouteTransitionMixin.buildPageTransitions<T>(
      this,
      context,
      reduced || _shared ? kAlwaysCompleteAnimation : animation,
      reduced ? kAlwaysDismissedAnimation : secondaryAnimation,
      _shared && !reduced
          ? FadeTransition(opacity: animation, child: child)
          : child,
    );
  }
}
