import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/router/mobile_page_route.dart';
import 'package:yuri/pages/member/desktop_member_route.dart';
import 'package:yuri/common/widgets/desktop_motion.dart';
import 'package:yuri/pages/setting/desktop/desktop_settings_center.dart';
import 'package:yuri/pages/onboarding/view.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Keep GetX's route matching, redirect and binding logic and customize the
/// resulting page route's animation only.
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
    if (route is! GetPageRoute<dynamic>) return route;
    if (PlatformUtils.isMobile) return MobilePageRoute<dynamic>.from(route);
    if (!PlatformUtils.isDesktop) return route;
    if (Uri.tryParse(route.settings.name ?? '')?.path == '/onboarding') {
      return OnboardingRoute(settings: route.settings);
    }
    final target = Uri.tryParse(route.settings.name ?? '');
    if (desktopPanelDestinations.contains(target?.path) &&
        target?.queryParameters['fullscreen'] != '1') {
      return desktopNamedSidePanel(route);
    }
    if (target?.path == '/member') {
      return DesktopMemberRoute(
        route,
        fullscreen: target?.queryParameters['fullscreen'] == '1',
      );
    }
    if (DesktopSettingsRoute.detailCategories.containsKey(target?.path)) {
      return DesktopSettingsRoute(
        settings: route.settings,
        initialDetail: (_) => route.page!(),
      );
    }
    if (DesktopSettingsRoute.matches(route.settings.name)) {
      return DesktopSettingsRoute(settings: route.settings);
    }
    return DesktopPageRoute<dynamic>.from(route);
  }

  @override
  List<Route<dynamic>> initialRoutesGenerate(String name) {
    if (PlatformUtils.isMobile) return [generator(RouteSettings(name: name))];
    if (!PlatformUtils.isDesktop) return super.initialRoutesGenerate(name);
    final first = generator(RouteSettings(name: name));
    if ((isDesktopSidePanelRoute(first) ||
            first is DesktopSettingsRoute ||
            (first is DesktopMemberRoute && !first.fullscreen)) &&
        (getPages?.any((page) => page.name == '/') ?? false)) {
      // Resolving the background route replaces GetX's active query parameters.
      final parameters = Map<String, String?>.of(Get.parameters);
      final background = generator(const RouteSettings(name: '/'));
      Get.parameters = parameters;
      return [background, first];
    }
    return [first];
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
    Transition.fadeIn => DesktopMotion.enter,
    Transition.noTransition => Duration.zero,
    _ => super.transitionDuration,
  };

  @override
  Duration get reverseTransitionDuration =>
      Get.defaultTransition == Transition.fadeIn
      ? DesktopMotion.exit
      : super.reverseTransitionDuration;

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
