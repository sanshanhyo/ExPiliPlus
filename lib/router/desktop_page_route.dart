import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/pages/setting/desktop/desktop_settings_center.dart';
import 'package:ex_piliplus/pages/onboarding/view.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Keep GetX's route matching, redirect and binding logic and customize the
/// resulting desktop route's animation only.
class AppMaterialApp extends GetMaterialApp {
  const AppMaterialApp({
    super.key,
    super.title,
    super.theme,
    super.darkTheme,
    super.themeMode,
    super.localizationsDelegates,
    super.locale,
    super.fallbackLocale,
    super.supportedLocales,
    super.localeResolutionCallback,
    super.initialRoute,
    super.getPages,
    super.unknownRoute,
    super.defaultTransition,
    super.builder,
    super.navigatorObservers,
    super.scrollBehavior,
  });

  @override
  Route<dynamic> generator(RouteSettings settings) {
    final route = super.generator(settings);
    if (!PlatformUtils.isDesktop || route is! GetPageRoute<dynamic>) {
      return route;
    }
    if (Uri.tryParse(route.settings.name ?? '')?.path == '/onboarding') {
      return OnboardingRoute(settings: route.settings);
    }
    if (DesktopSettingsRoute.matches(route.settings.name)) {
      return DesktopSettingsRoute(settings: route.settings);
    }
    return DesktopPageRoute<dynamic>.from(route);
  }

  @override
  List<Route<dynamic>> initialRoutesGenerate(String name) {
    if (!PlatformUtils.isDesktop) return super.initialRoutesGenerate(name);
    final first = generator(RouteSettings(name: name));
    return [
      if (first is DesktopSettingsRoute &&
          (getPages?.any((page) => page.name == '/') ?? false))
        generator(const RouteSettings(name: '/')),
      first,
    ];
  }
}

class DesktopPageRoute<T> extends GetPageRoute<T> {
  DesktopPageRoute({super.settings, required super.page});

  DesktopPageRoute.from(GetPageRoute<T> route)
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

  // The original macOS prediction detail used the Material zoom rendering
  // with the platform's 500ms MaterialPageRoute duration.
  static const predictionDuration = DesktopMotion.page;
  static final _zoomDelegatedTransition =
      const ZoomPageTransitionsBuilder().delegatedTransition;

  bool get _isZoom => Get.defaultTransition == Transition.zoom;

  @override
  Duration get transitionDuration => switch (Get.defaultTransition) {
    Transition.zoom => predictionDuration,
    Transition.noTransition => Duration.zero,
    _ => super.transitionDuration,
  };

  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      _isZoom ? _zoomDelegatedTransition : super.delegatedTransition;

  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) =>
      (_isZoom &&
          nextRoute is GetPageRoute<dynamic> &&
          !nextRoute.fullscreenDialog) ||
      super.canTransitionTo(nextRoute);
}
