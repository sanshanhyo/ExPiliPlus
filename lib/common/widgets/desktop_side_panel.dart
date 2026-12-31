import 'package:yuri/common/widgets/glass_surface.dart';

import 'dart:async';

import 'package:yuri/common/widgets/desktop_motion.dart';
import 'package:yuri/pages/main/widgets/desktop_shortcut_help.dart';
import 'package:yuri/utils/desktop_chrome.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

const desktopSidePanelWidth = 390.0;
const desktopPanelRadius = BorderRadius.horizontal(left: Radius.circular(16));

Color desktopPanelScrim(BuildContext context) =>
    Theme.of(context).colorScheme.scrim.withValues(alpha: .30);

double desktopPanelWidth(double available, {required bool halfWidth}) =>
    (halfWidth ? available / 2 : desktopSidePanelWidth)
        .clamp(desktopSidePanelWidth, double.infinity)
        .clamp(0.0, available);

final _openDesktopSidePanels = ValueNotifier(0);
int _openPanelCount = 0;
ValueListenable<int> get openDesktopSidePanels => _openDesktopSidePanels;

void _trackOpenPanel(int change) {
  _openPanelCount += change;
  void publish() => _openDesktopSidePanels.value = _openPanelCount;
  final scheduler = SchedulerBinding.instance;
  if (scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks) {
    // GetX may install or finalize a route while its navigator is building.
    scheduler.addPostFrameCallback((_) => publish());
  } else {
    publish();
  }
}

Future<void> showDesktopSidePanel(
  BuildContext context, {
  required String routeName,
  required WidgetBuilder builder,
  bool halfWidth = false,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final action = await navigator.push(
    _DesktopSidePanelRoute(
      settings: RouteSettings(name: routeName),
      builder: builder,
      halfWidth: halfWidth,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: desktopPanelScrim(context),
      topInset: DesktopChrome.showWindowsCaption ? 32 : 0,
      reducedMotion: DesktopMotion.reduced(context),
    ),
  );
  if (context.mounted) action?.call();
}

/// Named destinations use the root navigator's theme, including at startup.
const desktopPanelDestinations = {
  '/prediction',
  '/fav',
  '/history',
  '/download',
  '/subscription',
  '/myReply',
  '/whisper',
  '/later',
  '/fan',
  '/follow',
  '/hot',
  '/dynamics',
};

Route<dynamic> desktopNamedSidePanel(GetPageRoute<dynamic> route) {
  final path = Uri.parse(route.settings.name!).path;
  late final page = route.page!();
  final panel = _DesktopSidePanelRoute(
    settings: route.settings,
    builder: (_) => page,
    halfWidth: path == '/prediction' || path == '/hot' || path == '/dynamics',
    topInset: DesktopChrome.showWindowsCaption ? 32 : 0,
  );
  // Named routes have no showDesktopSidePanel caller to dispatch the action.
  // Let the closing page release GetX bindings before starting a new route.
  unawaited(panel.completed.then((action) => action?.call()));
  return panel;
}

bool isDesktopSidePanelRoute(Route<dynamic> route) =>
    route is _DesktopSidePanelRoute;

/// Navigation within the floating panel. Playback and other full-page
/// destinations can continue using the application's root navigator.
class DesktopSidePanelScope extends InheritedWidget {
  const DesktopSidePanelScope._(
    this._route, {
    required this.canGoBack,
    required super.child,
  });

  final _DesktopSidePanelRoute _route;
  final bool canGoBack;

  static const listGridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: 1,
    mainAxisSpacing: 2,
    mainAxisExtent: 105,
  );

  static DesktopSidePanelScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DesktopSidePanelScope>();

  Future<T?> push<T>(WidgetBuilder builder, {String? name}) async {
    final navigator = _route._navigator.currentState;
    if (!_route.isCurrent || navigator == null) return null;
    return navigator.push<T>(
      _route._page<T>(builder, name: name, isFirst: false),
    );
  }

  void back<T>([T? result]) => unawaited(_route._back(result));

  void close([VoidCallback? next]) => _route._close(next);

  Widget leading(BuildContext context) => IconButton(
    tooltip: canGoBack
        ? MaterialLocalizations.of(context).backButtonTooltip
        : context.l10n.commonClose,
    icon: Icon(canGoBack ? Icons.arrow_back : Icons.close),
    onPressed: back,
  );

  @override
  bool updateShouldNotify(DesktopSidePanelScope oldWidget) =>
      _route != oldWidget._route || canGoBack != oldWidget.canGoBack;
}

/// Opens the original page only after the panel has released its GetX controllers.
class DesktopPanelTitle extends StatelessWidget {
  const DesktopPanelTitle(
    this.routeName, {
    required this.child,
    this.arguments,
    super.key,
  });

  final String routeName;
  final Widget child;
  final Object? Function()? arguments;

  @override
  Widget build(BuildContext context) {
    final panel = DesktopSidePanelScope.maybeOf(context);
    if (panel == null) return child;
    return DesktopExpandableTitle(
      onExpand: () {
        final args = arguments?.call();
        final route = panel._route;
        final navigator = route.navigator;
        panel.close(() async {
          await route.completed;
          if (navigator?.mounted == true) {
            Get.toNamed(
              routeName,
              arguments: args,
              parameters: desktopPanelDestinations.contains(routeName)
                  ? const {'fullscreen': '1'}
                  : null,
            );
          }
        });
      },
      child: child,
    );
  }
}

class DesktopExpandableTitle extends StatelessWidget {
  const DesktopExpandableTitle({
    required this.child,
    required this.onExpand,
    super.key,
  });

  final Widget child;
  final VoidCallback? onExpand;

  @override
  Widget build(BuildContext context) => onExpand == null
      ? child
      : Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: child),
            IconButton(
              tooltip: context.l10n.playerFullScreen,
              icon: const Icon(Icons.open_in_full_rounded, size: 16),
              constraints: const BoxConstraints.tightFor(width: 32, height: 32),
              padding: EdgeInsets.zero,
              onPressed: onExpand,
            ),
          ],
        );
}

class _DesktopSidePanelRoute extends PopupRoute<VoidCallback>
    with PageRouteReportMixin<VoidCallback> {
  _DesktopSidePanelRoute({
    required super.settings,
    required this.builder,
    required this.halfWidth,
    this.themes,
    String? barrierLabel,
    Color? barrierColor,
    required this.topInset,
    bool? reducedMotion,
  }) : _label = barrierLabel,
       _scrim = barrierColor,
       _reduced = reducedMotion;

  final WidgetBuilder builder;
  final bool halfWidth;
  final CapturedThemes? themes;
  final double topInset;
  final String? _label;
  final Color? _scrim;
  final bool? _reduced;
  bool get reducedMotion =>
      _reduced ??
      (navigator != null && DesktopMotion.reduced(navigator!.context));
  final _navigator = GlobalKey<NavigatorState>();
  final _observer = _PanelNavigatorObserver();
  bool _closing = false;

  @override
  void install() {
    super.install();
    _trackOpenPanel(1);
  }

  @override
  void dispose() {
    _trackOpenPanel(-1);
    super.dispose();
  }

  @override
  String? get barrierLabel =>
      _label ??
      (navigator == null
          ? null
          : MaterialLocalizations.of(navigator!.context)
                .modalBarrierDismissLabel);

  @override
  Color get barrierColor =>
      _scrim ??
      (navigator == null
          ? Colors.black.withValues(alpha: .30)
          : desktopPanelScrim(navigator!.context));

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration =>
      reducedMotion ? Duration.zero : DesktopMotion.enter;

  @override
  Duration get reverseTransitionDuration =>
      reducedMotion ? Duration.zero : DesktopMotion.exit;

  @override
  Curve get barrierCurve => DesktopMotion.curve;

  Future<void> _back<T>([T? result]) async {
    final childNavigator = _navigator.currentState;
    if (childNavigator != null && await childNavigator.maybePop<T>(result)) {
      return;
    }
    _close();
  }

  void _close([VoidCallback? action]) {
    if (!isCurrent || _closing) return;
    _closing = true;
    navigator!.pop(action);
  }

  @override
  bool didPop(VoidCallback? result) {
    // Escape and the mouse back button are dispatched by the app's root
    // navigator. Give the visible panel page a chance to handle them first.
    final top = _observer.top;
    if (!_closing &&
        top != null &&
        top.popDisposition != RoutePopDisposition.bubble) {
      unawaited(_back());
      return false;
    }
    return super.didPop(result);
  }

  @override
  Widget buildModalBarrier() => AnimatedModalBarrier(
    dismissible: true,
    onDismiss: _close,
    semanticsLabel: barrierLabel,
    color: ColorTween(begin: Colors.transparent, end: barrierColor).animate(
      animation!.drive(CurveTween(curve: barrierCurve)),
    ),
  );

  GetPageRoute<T> _page<T>(
    WidgetBuilder builder, {
    required bool isFirst,
    String? name,
  }) => _DesktopSidePanelPageRoute<T>(
    settings: RouteSettings(name: name),
    reducedMotion: reducedMotion || isFirst,
    page: () => DesktopSidePanelScope._(
      this,
      canGoBack: !isFirst,
      child: Builder(builder: builder),
    ),
  );

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final panel = Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: EdgeInsets.only(top: topInset),
        child: DesktopMotion.transition(
          context,
          animation,
          Material(
            color: Colors.transparent,
            elevation: 8,
            clipBehavior: Clip.antiAlias,
            shape: const RoundedRectangleBorder(
              borderRadius: desktopPanelRadius,
            ),
            child: GlassSurface(
              radius: 0,
              level: GlassLevel.heavy,
              child: SafeArea(
                left: false,
                child: SizedBox(
                  width: desktopPanelWidth(
                    MediaQuery.widthOf(context),
                    halfWidth: halfWidth,
                  ),
                  height: double.infinity,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final media = MediaQuery.of(context);
                      final theme = Theme.of(context);
                      return MediaQuery(
                        data: media.copyWith(size: constraints.biggest),
                        child: Theme(
                          data: theme.copyWith(
                            scaffoldBackgroundColor: Colors.transparent,
                            appBarTheme: theme.appBarTheme.copyWith(
                              titleSpacing: 16,
                              titleTextStyle: theme.textTheme.titleLarge,
                            ),
                          ),
                          child: DesktopShortcutScope(
                            page: .sidePanel,
                            child: Navigator(
                              key: _navigator,
                              observers: [_observer],
                              onGenerateInitialRoutes: (_, _) => [
                                _page<void>(builder, isFirst: true),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          scale: 1,
        ),
      ),
    );
    return themes?.wrap(panel) ?? panel;
  }
}

class _DesktopSidePanelPageRoute<T> extends GetPageRoute<T> {
  _DesktopSidePanelPageRoute({
    required super.settings,
    required super.page,
    required this.reducedMotion,
  });

  final bool reducedMotion;

  @override
  Duration get transitionDuration =>
      reducedMotion ? Duration.zero : DesktopMotion.enter;

  @override
  Duration get reverseTransitionDuration =>
      reducedMotion ? Duration.zero : DesktopMotion.exit;

  @override
  DelegatedTransitionBuilder? get delegatedTransition => null;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => reducedMotion
      ? child
      : DesktopMotion.transition(context, animation, child, scale: 1);
}

/// Keep GetX's dependency cleanup associated with each nested route while the
/// root application continues to own Get.arguments and Get.currentRoute.
class _PanelNavigatorObserver extends GetObserver {
  ModalRoute<dynamic>? top;

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    super.didChangeTop(topRoute, previousTopRoute);
    top = topRoute is ModalRoute ? topRoute : null;
  }
}
