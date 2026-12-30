import 'package:yuri/pages/audio/mobile_mini_player.dart';
import 'package:yuri/common/widgets/visual_effects.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoRouteTransitionMixin;
import 'package:get/get.dart' hide navigator;
import 'package:yuri/utils/platform_utils.dart';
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

  /// Widget pushes bypass the named route generator in GetX. Keep the
  /// destination's real result type, even for contact pickers and editors.
  static Future<R?>? open<R>(
    Widget page, {
    Object? arguments,
    String? routeName,
    bool preventDuplicates = true,
  }) => openBuilder<R>(
    () => page,
    arguments: arguments,
    routeName: routeName ?? '/${page.runtimeType}',
    preventDuplicates: preventDuplicates,
  );

  static Future<R?>? openBuilder<R>(
    Widget Function() page, {
    Object? arguments,
    String? routeName,
    bool preventDuplicates = true,
  }) {
    if (!PlatformUtils.isMobile) {
      return Get.to<R>(
        page,
        routeName: routeName,
        arguments: arguments,
        preventDuplicates: preventDuplicates,
      );
    }
    final raw = (routeName ?? '/${page.runtimeType}').replaceAll('() => ', '');
    final path = raw.startsWith('/') ? raw : '/$raw';
    final name = Uri.tryParse(path)?.toString() ?? path;
    if (preventDuplicates && Get.currentRoute == name) return null;
    return Get.key.currentState?.push<R>(
      MobilePageRoute<R>(
        page: page,
        routeName: name,
        settings: RouteSettings(name: name, arguments: arguments),
      ),
    );
  }

  MobilePageRoute({required super.page, super.routeName, super.settings});

  /// Preserve the caller's Navigator (e.g. a sheet's nested navigator).
  static GetPageRoute<R> local<R>({required Widget Function() page}) =>
      PlatformUtils.isMobile
      ? MobilePageRoute<R>(page: page)
      : GetPageRoute<R>(page: page);

  static Duration tabDuration(BuildContext? context) =>
      motionDuration(context, 270);

  static Duration motionDuration(BuildContext? context, int milliseconds) {
    if (Get.defaultTransition == Transition.noTransition ||
        WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .disableAnimations) {
      return Duration.zero;
    }
    return VisualEffects.read(context).duration(milliseconds);
  }

  @override
  Widget buildContent(BuildContext context) {
    final child = super.buildContent(context);
    if (!PlatformUtils.isMobile || !MobileAudioDock.accepts(settings.name)) {
      return child;
    }
    return MobileAudioDock(child: child);
  }

  bool get _push =>
      Get.defaultTransition == Transition.native ||
      Get.defaultTransition == Transition.cupertino;

  bool get _settingsPanel {
    final path = Uri.tryParse(settings.name ?? '')?.path;
    return path == '/setting' || path == '/settingsSearch';
  }

  @override
  bool get opaque => !_settingsPanel;

  bool get _shared {
    final args = settings.arguments;
    return args is SharedElementFlight ||
        (args is Map && args['coverFlight'] != null);
  }

  VisualEffects get _effects => VisualEffects.read(navigator?.context);
  bool get _reduced =>
      _effects.reduced ||
      Get.defaultTransition == Transition.noTransition ||
      WidgetsBinding
          .instance
          .platformDispatcher
          .accessibilityFeatures
          .disableAnimations;

  @override
  Duration get transitionDuration {
    if (_reduced) return Duration.zero;
    if (!_push && !_shared && !_settingsPanel) {
      return _effects.duration(super.transitionDuration.inMilliseconds);
    }
    return _effects.duration(_shared ? 340 : 270);
  }

  @override
  Duration get reverseTransitionDuration {
    if (_reduced) return Duration.zero;
    if (!_push && !_shared && !_settingsPanel) {
      return _effects.duration(super.transitionDuration.inMilliseconds);
    }
    return _effects.duration(_shared ? 280 : 230);
  }

  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      _push || _shared || _settingsPanel ? null : super.delegatedTransition;

  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) {
    if (nextRoute is MobilePageRoute) {
      // Keep the source stationary under a flying cover or search field.
      if (nextRoute._settingsPanel || nextRoute._shared) return false;
      if (_push) return !nextRoute.fullscreenDialog;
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
    if (_settingsPanel) {
      if (reduced) return child;
      return SlideTransition(
        position: animation.drive(
          Tween(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).chain(CurveTween(curve: Curves.easeOutCubic)),
        ),
        child: child,
      );
    }
    if (!_push && !_shared) {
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

/// Re-read settings for each selection: a retained tab may still be mounted
/// when the user returns from the animation preferences screen.
class AppTabController extends TabController {
  AppTabController({
    required super.length,
    required super.vsync,
    super.initialIndex,
    super.animationDuration,
  });

  @override
  Duration get animationDuration => PlatformUtils.isMobile
      ? MobilePageRoute.tabDuration(Get.context)
      : super.animationDuration;

  @override
  void animateTo(int value, {Duration? duration, Curve curve = Curves.ease}) =>
      super.animateTo(
        value,
        duration: duration ?? animationDuration,
        curve: curve,
      );
}
