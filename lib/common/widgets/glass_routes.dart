import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/common/widgets/visual_effects.dart';

import 'dart:ui' as ui;

import 'package:get/get.dart' show Get, GetNavigation;

import 'package:material_ui/material_ui.dart';
import 'package:yuri/common/widgets/glass_surface.dart';

AnimationStyle? _popupMotion(
  BuildContext? context,
  AnimationStyle? custom, {
  int enter = 180,
  int exit = 140,
}) {
  if (context != null && MediaQuery.maybeDisableAnimationsOf(context) == true) {
    return AnimationStyle.noAnimation;
  }
  if (custom != null || !PlatformUtils.isMobile) return custom;
  final effects = VisualEffects.read(context);
  return effects.reduced
      ? AnimationStyle.noAnimation
      : AnimationStyle(
          duration: effects.duration(enter),
          reverseDuration: effects.duration(exit),
        );
}

/// Keep DialogRoute's focus trapping, result handling and accessibility intact.
Future<T?> showGlassDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
  String? barrierLabel,
  bool useSafeArea = true,
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
  Offset? anchorPoint,
  TraversalEdgeBehavior? traversalEdgeBehavior,
  bool fullscreenDialog = false,
  bool? requestFocus,
  AnimationStyle? animationStyle,
}) {
  final reduced = MediaQuery.disableAnimationsOf(context);
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierColor: barrierColor ?? Colors.black.withValues(alpha: .24),
    barrierLabel: barrierLabel,
    useSafeArea: useSafeArea,
    useRootNavigator: useRootNavigator,
    routeSettings: routeSettings,
    anchorPoint: anchorPoint,
    traversalEdgeBehavior: traversalEdgeBehavior,
    fullscreenDialog: fullscreenDialog,
    requestFocus: requestFocus,
    animationStyle: reduced
        ? AnimationStyle.noAnimation
        : animationStyle ??
              AnimationStyle(
                duration: VisualEffects.read(context).duration(240),
                reverseDuration: VisualEffects.read(context).duration(180),
                curve: Curves.easeOutCubic,
                reverseCurve: Curves.easeInCubic,
              ),
    builder: (ctx) {
      final child = builder(ctx);
      if (fullscreenDialog || barrierColor == Colors.transparent) return child;
      return ClipRect(
        child: BackdropFilter(
          enabled: VisualEffects.of(ctx).blur,
          filter: ui.ImageFilter.blur(sigmaX: 5, sigmaY: 5),
          child: child,
        ),
      );
    },
  );
}

enum SheetKind { actions, standard, immersive }

Future<T?> showGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  SheetKind kind = SheetKind.standard,
  Color? backgroundColor,
  String? barrierLabel,
  double? elevation,
  ShapeBorder? shape,
  Clip? clipBehavior,
  BoxConstraints? constraints,
  Color? barrierColor,
  bool isScrollControlled = false,
  double scrollControlDisabledMaxHeightRatio = 9 / 16,
  bool useRootNavigator = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool? showDragHandle,
  bool useSafeArea = false,
  RouteSettings? routeSettings,
  AnimationController? transitionAnimationController,
  Offset? anchorPoint,
  AnimationStyle? sheetAnimationStyle,
  bool? requestFocus,
}) {
  final floating = kind == SheetKind.actions;
  final radius = switch (kind) {
    SheetKind.actions => 24.0,
    SheetKind.standard => 28.0,
    SheetKind.immersive => 32.0,
  };
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierLabel: barrierLabel,
    elevation: elevation ?? 0,
    shape: shape ?? const RoundedRectangleBorder(),
    clipBehavior: clipBehavior ?? Clip.none,
    constraints: constraints,
    barrierColor: barrierColor ?? Colors.black.withValues(alpha: .26),
    isScrollControlled: isScrollControlled,
    scrollControlDisabledMaxHeightRatio: scrollControlDisabledMaxHeightRatio,
    useRootNavigator: useRootNavigator,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    showDragHandle: showDragHandle,
    useSafeArea: useSafeArea,
    routeSettings: routeSettings,
    transitionAnimationController: transitionAnimationController,
    anchorPoint: anchorPoint,
    sheetAnimationStyle: _popupMotion(
      context,
      sheetAnimationStyle,
      enter: 280,
      exit: 220,
    ),
    requestFocus: requestFocus,
    builder: (ctx) {
      if (backgroundColor == Colors.transparent) return builder(ctx);
      final pane = GlassSurface(
        radius: floating ? radius : 0,
        level: floating ? GlassLevel.medium : GlassLevel.heavy,
        color: backgroundColor,
        child: Material(
          type: MaterialType.transparency,
          child: Builder(builder: builder),
        ),
      );
      if (floating) {
        return SafeArea(
          top: false,
          child: Padding(padding: const EdgeInsets.all(12), child: pane),
        );
      }
      return ClipRRect(
        borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
        child: pane,
      );
    },
  );
}

/// Keep the stock PopupRoute for keyboard dismissal, positioning and focus.
Future<T?> showGlassMenu<T>({
  required BuildContext context,
  required RelativeRect position,
  required List<PopupMenuEntry<T>> items,
  T? initialValue,
  double? elevation,
  ShapeBorder? shape,
  bool useRootNavigator = false,
  BoxConstraints? constraints,
  AnimationStyle? popUpAnimationStyle,
  bool? requestFocus,
}) => showMenu<T>(
  context: context,
  position: position,
  useRootNavigator: useRootNavigator,
  shape: shape,
  elevation: elevation ?? 6,
  constraints: constraints,
  popUpAnimationStyle: _popupMotion(context, popUpAnimationStyle),
  requestFocus: requestFocus,
  clipBehavior: Clip.antiAlias,
  // Preserve native scroll-to-selection for long lists of choices.
  initialValue: initialValue,
  color: initialValue == null ? Colors.transparent : null,
  menuPadding: initialValue == null ? EdgeInsets.zero : null,
  items: initialValue != null || items.firstOrNull is GlassMenuGroup
      ? items
      : [GlassMenuGroup<T>(items)],
);

class GlassMenuGroup<T> extends PopupMenuEntry<T> {
  const GlassMenuGroup(this.entries, {super.key});
  final List<PopupMenuEntry<T>> entries;
  @override
  double get height =>
      entries.fold<double>(12, (sum, item) => sum + item.height);
  @override
  bool represents(T? value) => false;
  @override
  State<GlassMenuGroup<T>> createState() => _GlassMenuGroupState<T>();
}

class _GlassMenuGroupState<T> extends State<GlassMenuGroup<T>> {
  final _bounds = GlobalKey();
  Rect? highlight;
  void _move(BuildContext row) {
    final box = row.findRenderObject() as RenderBox?;
    final host = _bounds.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || host == null || !box.hasSize) return;
    final next = box.localToGlobal(Offset.zero, ancestor: host) & box.size;
    if (next != highlight) setState(() => highlight = next);
  }

  @override
  Widget build(BuildContext context) {
    final speed = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : VisualEffects.of(context).duration(95);
    return GlassSurface(
      radius: 16,
      padding: const EdgeInsets.all(5),
      child: Material(
        type: MaterialType.transparency,
        child: MouseRegion(
          onExit: (_) {
            if (mounted) setState(() => highlight = null);
          },
          child: Stack(
            key: _bounds,
            children: [
              if (highlight case final rect?)
                AnimatedPositioned.fromRect(
                  duration: speed,
                  curve: Curves.easeOutCubic,
                  rect: rect,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: ColorScheme.of(context).primary
                            .withValues(alpha: .14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: .12),
                          width: .5,
                        ),
                      ),
                    ),
                  ),
                ),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final entry in widget.entries)
                    if (entry is PopupMenuItem<T> && entry.enabled)
                      Builder(
                        builder: (row) => MouseRegion(
                          onEnter: (_) => _move(row),
                          child: Theme(
                            data: Theme.of(context)
                                .copyWith(hoverColor: Colors.transparent),
                            child: entry,
                          ),
                        ),
                      )
                    else
                      entry,
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Keep a real PopupMenuButton so existing keys, shortcuts and secondary taps
/// continue to open the same menu. Selected lists retain native auto-scrolling.
PopupMenuButton<T> glassPopupButton<T>({
  Key? key,
  required PopupMenuItemBuilder<T> itemBuilder,
  T? initialValue,
  VoidCallback? onOpened,
  ValueChanged<T>? onSelected,
  VoidCallback? onCanceled,
  String? tooltip,
  double? elevation,
  Color? shadowColor,
  Color? surfaceTintColor,
  EdgeInsetsGeometry padding = const EdgeInsets.all(8),
  EdgeInsetsGeometry? menuPadding,
  Widget? child,
  BorderRadius? borderRadius,
  double? splashRadius,
  Widget? icon,
  double? iconSize,
  Offset offset = Offset.zero,
  bool enabled = true,
  ShapeBorder? shape,
  Color? color,
  Color? iconColor,
  bool? enableFeedback,
  BoxConstraints? constraints,
  PopupMenuPosition? position,
  Clip clipBehavior = Clip.antiAlias,
  bool useRootNavigator = false,
  AnimationStyle? popUpAnimationStyle,
  RouteSettings? routeSettings,
  ButtonStyle? style,
  bool? requestFocus,
}) {
  final grouped = initialValue == null;
  return PopupMenuButton<T>(
    key: key,
    itemBuilder: (ctx) {
      final entries = itemBuilder(ctx);
      if (!grouped || entries.isEmpty) return entries;
      return [GlassMenuGroup<T>(entries)];
    },
    initialValue: initialValue,
    onOpened: onOpened,
    onSelected: onSelected,
    onCanceled: onCanceled,
    tooltip: tooltip,
    elevation: elevation,
    shadowColor: shadowColor,
    surfaceTintColor: grouped ? Colors.transparent : surfaceTintColor,
    padding: padding,
    menuPadding: grouped ? EdgeInsets.zero : menuPadding,
    borderRadius: borderRadius,
    splashRadius: splashRadius,
    icon: icon,
    iconSize: iconSize,
    offset: offset,
    enabled: enabled,
    shape: shape,
    color: grouped ? Colors.transparent : color,
    iconColor: iconColor,
    enableFeedback: enableFeedback,
    constraints: constraints,
    position: position,
    clipBehavior: clipBehavior,
    useRootNavigator: useRootNavigator,
    popUpAnimationStyle: PlatformUtils.isMobile
        ? _popupMotion(Get.context, popUpAnimationStyle)
        : popUpAnimationStyle,
    routeSettings: routeSettings,
    style: style,
    requestFocus: requestFocus,
    child: child,
  );
}
