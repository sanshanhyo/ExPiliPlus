import 'dart:async';
import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion_surface.dart';
import 'package:ex_piliplus/pages/main/widgets/desktop_account_menu_actions.dart';
import 'package:ex_piliplus/utils/desktop_shortcuts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the desktop account menu beside the avatar in the main sidebar.
class DesktopAccountMenuAnchor extends StatefulWidget {
  const DesktopAccountMenuAnchor({super.key, required this.childBuilder});

  final Widget Function(BuildContext context, VoidCallback onPressed)
  childBuilder;

  @override
  State<DesktopAccountMenuAnchor> createState() =>
      _DesktopAccountMenuAnchorState();
}

class _DesktopAccountMenuAnchorState extends State<DesktopAccountMenuAnchor> {
  bool _isOpen = false;

  Future<void> _open() async {
    if (_isOpen) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    final overlay = navigator.overlay?.context.findRenderObject();
    final anchor = context.findRenderObject();
    if (overlay is! RenderBox ||
        anchor is! RenderBox ||
        !overlay.hasSize ||
        !anchor.hasSize) {
      return;
    }
    final origin = anchor.localToGlobal(Offset.zero, ancestor: overlay);
    final route = _DesktopAccountMenuRoute(
      anchorRight: origin.dx + anchor.size.width,
      anchorTopFromBottom: overlay.size.height - origin.dy,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      reducedMotion: DesktopMotion.reduced(context),
      invoke: (action) {
        if (mounted) DesktopAccountMenuActions.invoke(context, action);
      },
    );

    _isOpen = true;
    try {
      final action = await navigator.push(route);
      action?.call();
      await route.completed;
    } finally {
      _isOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) =>
      widget.childBuilder(context, () => unawaited(_open()));
}

class _DesktopAccountMenuRoute extends PopupRoute<VoidCallback> {
  _DesktopAccountMenuRoute({
    required this.anchorRight,
    required this.anchorTopFromBottom,
    required this.themes,
    required this.barrierLabel,
    required this.reducedMotion,
    required this.invoke,
  });

  final double anchorRight;
  final double anchorTopFromBottom;
  final CapturedThemes themes;
  final bool reducedMotion;
  final ValueChanged<DesktopAccountMenuAction> invoke;

  LocalHistoryEntry? _submenuHistory;

  @override
  final String barrierLabel;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration =>
      reducedMotion ? Duration.zero : DesktopMotion.enter;

  @override
  Duration get reverseTransitionDuration =>
      reducedMotion ? Duration.zero : DesktopMotion.exit;

  void registerSubmenu(VoidCallback onClose) {
    if (_submenuHistory != null) return;
    final history = LocalHistoryEntry(
      impliesAppBarDismissal: false,
      onRemove: () {
        _submenuHistory = null;
        onClose();
      },
    );
    _submenuHistory = history;
    // The application's global Escape handler pops the active route. Treat a
    // submenu as one level of local history so the first Escape closes it.
    addLocalHistoryEntry(history);
  }

  void closeSubmenu() => _submenuHistory?.remove();

  void dismiss([VoidCallback? action]) {
    if (!isCurrent) return;
    closeSubmenu();
    navigator!.pop(action);
  }

  @override
  Widget buildModalBarrier() => ModalBarrier(
    dismissible: true,
    onDismiss: dismiss,
    semanticsLabel: barrierLabel,
  );

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => themes.wrap(_DesktopAccountMenu(route: this, motion: animation));
}

enum _AccountSubmenu { tools, more }

class _DesktopAccountMenu extends StatefulWidget {
  const _DesktopAccountMenu({required this.route, required this.motion});

  final _DesktopAccountMenuRoute route;
  final Animation<double> motion;

  @override
  State<_DesktopAccountMenu> createState() => _DesktopAccountMenuState();
}

class _DesktopAccountMenuState extends State<_DesktopAccountMenu> {
  static const _edge = 8.0;
  static const _gap = 7.0;
  static const _menuWidth = 330.0;
  static const _submenuWidth = 212.0;
  static const _minMenuWidth = 278.0;
  static const _minSubmenuWidth = 180.0;
  static const _hoverOpenDelay = Duration(milliseconds: 150);
  static const _hoverCloseDelay = Duration(milliseconds: 250);

  final _stackKey = GlobalKey();
  final _toolsKey = GlobalKey();
  final _moreKey = GlobalKey();
  final _toolsFocus = FocusNode(debugLabel: 'Account tools');
  final _moreFocus = FocusNode(debugLabel: 'More account features');
  final _submenuFocus = FocusScopeNode(debugLabel: 'Account submenu');
  final _firstSubmenuItem = FocusNode(debugLabel: 'First account submenu item');
  Timer? _openTimer;
  Timer? _closeTimer;
  _AccountSubmenu? _submenu;
  double _submenuAnchorFromBottom = 0;

  _DesktopAccountMenuRoute get _route => widget.route;

  @override
  void dispose() {
    _cancelHoverTimers();
    _toolsFocus.dispose();
    _moreFocus.dispose();
    _submenuFocus.dispose();
    _firstSubmenuItem.dispose();
    super.dispose();
  }

  void _cancelHoverTimers() {
    _openTimer?.cancel();
    _closeTimer?.cancel();
  }

  GlobalKey _keyFor(_AccountSubmenu group) =>
      group == .tools ? _toolsKey : _moreKey;

  FocusNode _focusFor(_AccountSubmenu group) =>
      group == .tools ? _toolsFocus : _moreFocus;

  void _showSubmenu(_AccountSubmenu group, {bool moveFocus = false}) {
    if (!mounted || !_route.isCurrent) return;
    _cancelHoverTimers();
    if (_submenu != group) {
      final stack = _stackKey.currentContext?.findRenderObject();
      final trigger = _keyFor(group).currentContext?.findRenderObject();
      if (stack is RenderBox && trigger is RenderBox) {
        _submenuAnchorFromBottom =
            stack.size.height -
            trigger.localToGlobal(Offset.zero, ancestor: stack).dy;
      }
      setState(() => _submenu = group);
      _route.registerSubmenu(_onSubmenuClosed);
    }
    if (moveFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _submenu == group) _firstSubmenuItem.requestFocus();
      });
    }
  }

  void _onSubmenuClosed() {
    _cancelHoverTimers();
    if (!mounted) return;
    final group = _submenu;
    final restoreFocus = _submenuFocus.hasFocus;
    setState(() => _submenu = null);
    if (restoreFocus && group != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _route.isCurrent && _submenu == null) {
          _focusFor(group).requestFocus();
        }
      });
    }
  }

  void _onTriggerEntered(_AccountSubmenu group) {
    _cancelHoverTimers();
    if (_submenu != group) {
      _openTimer = Timer(_hoverOpenDelay, () => _showSubmenu(group));
    }
  }

  void _closeSubmenuAfterHover() {
    _cancelHoverTimers();
    if (_submenu == null) return;
    _closeTimer = Timer(_hoverCloseDelay, () {
      if (mounted && !_submenuFocus.hasFocus) _route.closeSubmenu();
    });
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (DesktopShortcut.escape.matches(event)) {
      if (_submenu == null) {
        _route.dismiss();
      } else {
        _route.closeSubmenu();
      }
      return .handled;
    }
    if (DesktopShortcut.right.matches(event, useDefault: true)) {
      final group = _toolsFocus.hasFocus
          ? _AccountSubmenu.tools
          : _moreFocus.hasFocus
          ? _AccountSubmenu.more
          : null;
      if (group != null) {
        _showSubmenu(group, moveFocus: true);
        return .handled;
      }
    }
    if (DesktopShortcut.left.matches(event, useDefault: true) &&
        _submenu != null) {
      _route.closeSubmenu();
      return .handled;
    }
    if (DesktopShortcut.down.matches(event, repeat: true, useDefault: true)) {
      FocusManager.instance.primaryFocus?.nextFocus();
      return .handled;
    }
    if (DesktopShortcut.up.matches(event, repeat: true, useDefault: true)) {
      FocusManager.instance.primaryFocus?.previousFocus();
      return .handled;
    }
    return .ignored;
  }

  String _label(String simplified, String traditional, String english) =>
      switch (Localizations.localeOf(context)) {
        Locale(languageCode: 'zh', scriptCode: 'Hant') => traditional,
        Locale(languageCode: 'zh') => simplified,
        _ => english,
      };

  String _groupLabel(_AccountSubmenu group) => switch (group) {
    .tools => _label('小工具', '小工具', 'Tools'),
    .more => _label('更多功能', '更多功能', 'More features'),
  };

  Widget _action({
    required String label,
    required IconData icon,
    required DesktopAccountMenuAction action,
    Widget? trailing,
    FocusNode? focusNode,
  }) => _AccountMenuRow(
    label: label,
    icon: icon,
    trailing: trailing,
    focusNode: focusNode,
    onPressed: () {
      if (action == .incognito) {
        _route.invoke(action);
      } else {
        final invoke = _route.invoke;
        _route.dismiss(() => invoke(action));
      }
    },
  );

  Widget _group(_AccountSubmenu group, {required bool canCascade}) {
    final isOpen = _submenu == group;
    return MouseRegion(
      key: _keyFor(group),
      onEnter: canCascade ? (_) => _onTriggerEntered(group) : null,
      onExit: canCascade ? (_) => _closeSubmenuAfterHover() : null,
      child: Semantics(
        expanded: isOpen,
        child: _AccountMenuRow(
          label: _groupLabel(group),
          icon: group == .tools
              ? Icons.widgets_outlined
              : Icons.extension_outlined,
          trailing: const Icon(Icons.chevron_right_rounded, size: 18),
          selected: isOpen,
          focusNode: _focusFor(group),
          onPressed: () {
            if (isOpen && _openTimer?.isActive != true) {
              _route.closeSubmenu();
            } else {
              _showSubmenu(group, moveFocus: true);
            }
          },
        ),
      ),
    );
  }

  List<Widget> _mainEntries({required bool canCascade}) {
    final l10n = context.l10n;
    return [
      DesktopAccountMenuHeader(onDismiss: _route.dismiss),
      const _AccountMenuDivider(),
      _action(
        label: l10n.mineSubscriptions,
        icon: Icons.subscriptions_outlined,
        action: .subscription,
      ),
      _action(
        label: l10n.memberTabFavorites,
        icon: Icons.star_border_rounded,
        action: .favorites,
      ),
      _action(
        label: l10n.mineDownloads,
        icon: Icons.download_outlined,
        action: .offline,
      ),
      _action(
        label: l10n.mineWatchLater,
        icon: Icons.watch_later_outlined,
        action: .watchLater,
      ),
      _action(
        label: l10n.mineWatchHistory,
        icon: Icons.history_rounded,
        action: .history,
      ),
      const SizedBox(height: 3),
      _group(.tools, canCascade: canCascade),
      _group(.more, canCascade: canCascade),
      const _AccountMenuDivider(),
      _action(
        label: l10n.settingsTitle,
        icon: Icons.settings_outlined,
        action: .settings,
      ),
      _action(
        label: l10n.settingsSwitchAccount,
        icon: Icons.switch_account_outlined,
        action: .switchAccount,
      ),
    ];
  }

  List<Widget> _secondaryEntries(
    _AccountSubmenu group, {
    required bool canCascade,
  }) => [
    if (!canCascade) ...[
      _AccountMenuRow(
        label: _groupLabel(group),
        icon: Icons.arrow_back_rounded,
        onPressed: _route.closeSubmenu,
      ),
      const _AccountMenuDivider(),
    ],
    if (group == .tools) ...[
      _action(
        label: context.l10n.mineCommentHistory,
        icon: Icons.chat_bubble_outline_rounded,
        action: .comments,
        focusNode: _firstSubmenuItem,
      ),
      _action(
        label: _label('无痕模式', '無痕模式', 'Incognito'),
        icon: MdiIcons.incognito,
        action: .incognito,
        trailing: const DesktopAccountIncognitoState(),
      ),
      _action(
        label: _label('主题颜色切换', '主題顏色切換', 'Theme color'),
        icon: Icons.palette_outlined,
        action: .theme,
        trailing: const DesktopAccountThemeState(),
      ),
    ] else
      _action(
        label: _label('预测中心', '預測中心', 'Prediction Center'),
        icon: Icons.query_stats_rounded,
        action: .prediction,
        focusNode: _firstSubmenuItem,
      ),
  ];

  Widget _submenuSurface(_AccountSubmenu group, {required bool canCascade}) =>
      FocusScope(
        node: _submenuFocus,
        child: MouseRegion(
          onEnter: canCascade ? (_) => _cancelHoverTimers() : null,
          onExit: canCascade ? (_) => _closeSubmenuAfterHover() : null,
          child: _AccountMenuSurface(
            children: _secondaryEntries(group, canCascade: canCascade),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final safePadding = MediaQuery.paddingOf(context);
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: LayoutBuilder(
        builder: (context, viewport) {
          final leftEdge = safePadding.left + _edge;
          final rightEdge = viewport.maxWidth - safePadding.right - _edge;
          final left = (_route.anchorRight + _edge)
              .clamp(leftEdge, math.max(leftEdge, rightEdge - _minMenuWidth))
              .toDouble();
          final availableWidth = math.max(0.0, rightEdge - left);
          final canCascade =
              availableWidth >= _minMenuWidth + _gap + _minSubmenuWidth;
          final width = math.min(
            _menuWidth,
            availableWidth - (canCascade ? _minSubmenuWidth + _gap : 0.0),
          );
          final topEdge = safePadding.top + _edge;
          final bottomEdge = safePadding.bottom + _edge;
          final bottom = (_route.anchorTopFromBottom + _edge)
              .clamp(
                bottomEdge,
                math.max(bottomEdge, viewport.maxHeight - topEdge - 120),
              )
              .toDouble();
          final maxHeight = math.max(
            0.0,
            viewport.maxHeight - topEdge - bottom,
          );
          final submenu = _submenu;
          return Stack(
            key: _stackKey,
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: left,
                bottom: bottom,
                width: width,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxHeight),
                  child: DesktopMotion.transition(
                    context,
                    widget.motion,
                    canCascade || submenu == null
                        ? _AccountMenuSurface(
                            children: _mainEntries(canCascade: canCascade),
                          )
                        : DesktopMotionEntrance(
                            key: ValueKey(submenu),
                            alignment: Alignment.bottomLeft,
                            child: _submenuSurface(submenu, canCascade: false),
                          ),
                    alignment: Alignment.bottomLeft,
                    offset: const Offset(0, 4),
                  ),
                ),
              ),
              if (canCascade && submenu != null)
                Positioned(
                  left: left + width + _gap,
                  top: topEdge,
                  bottom: bottomEdge,
                  width: math.min(_submenuWidth, availableWidth - width - _gap),
                  child: CustomSingleChildLayout(
                    delegate: _SubmenuPosition(
                      top:
                          viewport.maxHeight -
                          _submenuAnchorFromBottom -
                          topEdge -
                          _edge,
                    ),
                    child: DesktopMotion.transition(
                      context,
                      widget.motion,
                      DesktopMotionEntrance(
                        key: ValueKey(submenu),
                        alignment: Alignment.topLeft,
                        child: _submenuSurface(submenu, canCascade: true),
                      ),
                      alignment: Alignment.topLeft,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SubmenuPosition extends SingleChildLayoutDelegate {
  const _SubmenuPosition({required this.top});

  final double top;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        minWidth: constraints.maxWidth,
        maxWidth: constraints.maxWidth,
        maxHeight: constraints.maxHeight,
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) =>
      Offset(0, top.clamp(0.0, math.max(0.0, size.height - childSize.height)));

  @override
  bool shouldRelayout(_SubmenuPosition oldDelegate) => top != oldDelegate.top;
}

class _AccountMenuSurface extends StatelessWidget {
  const _AccountMenuSurface({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerHigh,
      elevation: 9,
      shadowColor: colors.shadow.withValues(alpha: 0.38),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.70)),
      ),
      child: SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.all(7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

class _AccountMenuDivider extends StatelessWidget {
  const _AccountMenuDivider();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 4),
    child: Divider(height: 13),
  );
}

class _AccountMenuRow extends StatelessWidget {
  const _AccountMenuRow({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.trailing,
    this.focusNode,
    this.selected = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final Widget? trailing;
  final FocusNode? focusNode;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return TextButton(
      focusNode: focusNode,
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: colors.onSurface,
        backgroundColor: selected ? colors.surfaceContainerHighest : null,
        textStyle: theme.textTheme.bodyMedium,
        minimumSize: const Size(0, 37),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: colors.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
          if (trailing case final trailing?) ...[
            const SizedBox(width: 8),
            trailing,
          ],
        ],
      ),
    );
  }
}
