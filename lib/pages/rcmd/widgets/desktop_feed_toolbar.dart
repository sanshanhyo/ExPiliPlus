import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion_surface.dart';
import 'package:ex_piliplus/pages/rcmd/controller.dart';
import 'package:ex_piliplus/pages/rcmd/widgets/desktop_feed_layout.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

enum _FeedAction { previous, next, refresh, retry }

class DesktopFeedToolbar extends StatelessWidget {
  const DesktopFeedToolbar({
    super.key,
    required this.controller,
    this.compact = false,
  });

  final RcmdController controller;
  final bool compact;

  static const width = 128.0;

  void _onSelected(Object action) {
    switch (action) {
      case _FeedAction.previous:
        controller.desktopPrevious();
      case _FeedAction.next:
        controller.desktopNext();
      case _FeedAction.refresh:
        controller.toTopAndRefresh();
      case _FeedAction.retry:
        controller.desktopRetry();
      case DesktopFeedDensity density:
        DesktopFeedLayout.instance.select(density);
    }
  }

  List<PopupMenuEntry<Object>> _densityItems(BuildContext context) {
    final density = DesktopFeedLayout.instance.density;
    return DesktopFeedDensity.values
        .map(
          (value) => CheckedPopupMenuItem<Object>(
            value: value,
            checked: density == value,
            child: Text(value.label(context)),
          ),
        )
        .toList();
  }

  Widget _button({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
    bool refreshing = false,
  }) => SizedBox(
    width: 32,
    height: 36,
    child: IconButton(
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      tooltip: tooltip,
      onPressed: onPressed,
      icon: refreshing ? const _DesktopRefreshIcon() : Icon(icon, size: 20),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final busy = controller.desktopLoading.value;
      final refreshing = controller.desktopRefreshing.value;
      final error = controller.desktopErrorText(context.l10n.desktopFeedFailed);
      final canGoBack = controller.desktopCanGoBack.value && !busy;
      final canGoForward = controller.desktopCanGoForward.value && !busy;
      if (compact) {
        return SizedBox(
          width: 32,
          height: 36,
          child: glassPopupButton<Object>(
            popUpAnimationStyle: desktopPopupAnimationStyle(context),
            tooltip: context.l10n.desktopFeedControls,
            padding: EdgeInsets.zero,
            iconSize: 20,
            icon: refreshing
                ? const _DesktopRefreshIcon()
                : const Icon(Icons.tune),
            onSelected: _onSelected,
            itemBuilder: (context) => [
              PopupMenuItem(
                value: _FeedAction.previous,
                enabled: canGoBack,
                child: Text(context.l10n.desktopFeedPrevious),
              ),
              PopupMenuItem(
                value: _FeedAction.next,
                enabled: canGoForward,
                child: Text(context.l10n.desktopFeedNext),
              ),
              PopupMenuItem(
                value: error.isNotEmpty
                    ? _FeedAction.retry
                    : _FeedAction.refresh,
                enabled: !busy,
                child: Text(
                  error.isNotEmpty
                      ? context.l10n.commonTapToRetry
                      : context.l10n.commonRefresh,
                ),
              ),
              const PopupMenuDivider(),
              ..._densityItems(context),
            ],
          ),
        );
      }
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _button(
            icon: Icons.chevron_left,
            tooltip: context.l10n.desktopFeedPrevious,
            onPressed: canGoBack ? controller.desktopPrevious : null,
          ),
          _button(
            icon: Icons.chevron_right,
            tooltip: context.l10n.desktopFeedNext,
            onPressed: canGoForward ? controller.desktopNext : null,
          ),
          _button(
            icon: error.isNotEmpty ? Icons.error_outline : Icons.refresh,
            tooltip: error.isNotEmpty
                ? '${context.l10n.commonTapToRetry}\n$error'
                : context.l10n.commonRefresh,
            onPressed: busy
                ? null
                : error.isNotEmpty
                ? controller.desktopRetry
                : controller.toTopAndRefresh,
            refreshing: refreshing,
          ),
          SizedBox(
            width: 32,
            height: 36,
            child: glassPopupButton<Object>(
              tooltip: context.l10n.desktopFeedDensity,
              popUpAnimationStyle: desktopPopupAnimationStyle(context),
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.grid_view_outlined, size: 19),
              onSelected: _onSelected,
              itemBuilder: _densityItems,
            ),
          ),
        ],
      );
    });
  }
}

class _DesktopRefreshIcon extends StatefulWidget {
  const _DesktopRefreshIcon();

  @override
  State<_DesktopRefreshIcon> createState() => _DesktopRefreshIconState();
}

class _DesktopRefreshIconState extends State<_DesktopRefreshIcon>
    with SingleTickerProviderStateMixin {
  late final _rotation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (DesktopMotion.reduced(context)) {
      _rotation
        ..stop()
        ..value = 0;
    } else {
      _rotation.repeat();
    }
  }

  @override
  void dispose() {
    _rotation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
    turns: _rotation,
    child: const Icon(Icons.refresh, size: 20),
  );
}
