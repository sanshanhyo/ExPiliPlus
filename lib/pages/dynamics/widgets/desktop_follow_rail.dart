import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';

import 'dart:async';

import 'package:ex_piliplus/common/widgets/desktop_menu.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion_surface.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/models/dynamics/up.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/desktop_author_hover_card.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/desktop_browsing_preferences.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:material_ui/material_ui.dart';

/// The independently scrolling list of authors next to the desktop feed.
class DesktopFollowRail extends StatefulWidget {
  const DesktopFollowRail({
    super.key,
    required this.selectedMid,
    required this.onSelectUp,
    required this.onOpenLive,
    this.data,
    this.onLoadMore,
    this.onRetry,
    this.scrollController,
    this.isLoading = false,
    this.hasError = false,
    this.forceCollapsed = false,
    this.accountMid,
    this.active = true,
  });

  static const collapsedSettingKey = SettingBoxKey.desktopDynamicsRailCollapsed;
  static const expandedWidth = 192.0;
  static const collapsedWidth = 56.0;
  static String pinnedSettingKey(int mid) =>
      'desktopDynamicsPinnedAuthors:$mid';

  final FollowUpModel? data;
  final int selectedMid;
  final ValueChanged<int> onSelectUp;
  final ValueChanged<LiveUserItem> onOpenLive;
  final VoidCallback? onLoadMore;
  final VoidCallback? onRetry;
  final ScrollController? scrollController;
  final bool isLoading;
  final bool hasError;
  final bool forceCollapsed;
  final int? accountMid;
  final bool active;

  @override
  State<DesktopFollowRail> createState() => _DesktopFollowRailState();
}

class _DesktopFollowRailState extends State<DesktopFollowRail> {
  late int _pinOwner;
  late List<UpItem> _pinned;
  late bool _collapsed = DesktopBrowsingPreferences.followRailCollapsed;

  late final _localScroll = ScrollController();
  ScrollController get _scroll => widget.scrollController ?? _localScroll;
  int _autoPages = 0;
  bool _checkQueued = false;

  bool get _canPage =>
      widget.active &&
      !widget.isLoading &&
      !widget.hasError &&
      widget.data != null &&
      widget.onLoadMore != null;

  // A short first batch cannot cause a ScrollUpdate, so measure on layout.
  // Bound automatic attempts even when every page contains duplicate authors.
  void _queueFill() {
    if (!_canPage || _checkQueued || _autoPages >= 3) return;
    _checkQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkQueued = false;
      if (!mounted ||
          !_canPage ||
          !_scroll.hasClients ||
          !_scroll.position.hasContentDimensions ||
          _scroll.position.extentAfter >= 160 ||
          _autoPages >= 3) {
        return;
      }
      _autoPages++;
      widget.onLoadMore!();
    });
  }

  bool get _isCollapsed => widget.forceCollapsed || _collapsed;

  @override
  void initState() {
    super.initState();
    _loadPins();
    _queueFill();
    DesktopBrowsingPreferences.revision.addListener(_readCollapsedPreference);
  }

  void _readCollapsedPreference() {
    final collapsed = DesktopBrowsingPreferences.followRailCollapsed;
    if (_collapsed != collapsed) setState(() => _collapsed = collapsed);
  }

  @override
  void dispose() {
    DesktopBrowsingPreferences.revision.removeListener(
      _readCollapsedPreference,
    );
    _localScroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(DesktopFollowRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_pinOwner != (widget.accountMid ?? Accounts.main.mid)) _loadPins();
    if (!identical(oldWidget.data, widget.data) || !oldWidget.active) {
      _autoPages = 0;
    }
    _queueFill();
  }

  void _loadPins() {
    _pinOwner = widget.accountMid ?? Accounts.main.mid;
    final saved = GStorage.setting.get(
      DesktopFollowRail.pinnedSettingKey(_pinOwner),
    );
    final seen = <int>{};
    _pinned = [
      if (saved is List)
        for (final value in saved)
          if (value case {'mid': final int mid} when mid > 0 && seen.add(mid))
            UpItem(
              mid: mid,
              uname: switch (value['uname']) {
                final String name => name,
                _ => null,
              },
              face: switch (value['face']) {
                final String face => face,
                _ => null,
              },
            ),
    ];
  }

  void _savePins() => unawaited(
    GStorage.setting.put(
      DesktopFollowRail.pinnedSettingKey(_pinOwner),
      [
        for (final item in _pinned)
          {'mid': item.mid, 'uname': item.uname, 'face': item.face},
      ],
    ),
  );

  Future<void> _showPinMenu(
    BuildContext context,
    UpItem item,
    Offset position,
  ) async {
    if (item.mid <= 0) return;
    final owner = _pinOwner;
    final pinned = _pinned.contains(item);
    final toggle = await showGlassMenu<bool>(
      context: context,
      popUpAnimationStyle: desktopPopupAnimationStyle(context),
      position: DesktopMenu.anchor(context, position),
      shape: DesktopMenu.shape,
      items: [
        PopupMenuItem(
          value: true,
          height: DesktopMenu.itemHeight,
          child: DesktopMenu.label(
            Icon(pinned ? Icons.push_pin : Icons.push_pin_outlined),
            pinned ? context.l10n.commonUnpin : context.l10n.commonPin,
          ),
        ),
      ],
    );
    if (toggle != true ||
        !mounted ||
        owner != (widget.accountMid ?? Accounts.main.mid)) {
      return;
    }
    setState(() {
      if (pinned) {
        _pinned.remove(item);
      } else if (!_pinned.contains(item)) {
        _pinned.add(UpItem(mid: item.mid, uname: item.uname, face: item.face));
      }
    });
    _savePins();
  }

  void _reorderPins(int oldIndex, int newIndex) {
    if (oldIndex == newIndex) return;
    setState(() => _pinned.insert(newIndex, _pinned.removeAt(oldIndex)));
    _savePins();
  }

  void _toggleCollapsed() {
    setState(() => _collapsed = !_collapsed);
    unawaited(
      GStorage.setting
          .put(DesktopFollowRail.collapsedSettingKey, _collapsed)
          .then((_) => DesktopBrowsingPreferences.onChanged(_collapsed)),
    );
  }

  void _select(UpItem item) {
    if (item.hasUpdate == true) {
      setState(() => item.hasUpdate = false);
    }
    widget.onSelectUp(item.mid);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final collapsed = _isCollapsed;
    final liveItems = widget.data?.liveUsers?.items ?? const <LiveUserItem>[];
    final allUpdates = widget.data?.upList ?? const <UpItem>[];
    final pinnedMids = _pinned.map((item) => item.mid).toSet();
    final currentAuthors = {
      for (final item in liveItems) item.mid: item,
      for (final item in allUpdates) item.mid: item,
    };
    final upItems = allUpdates
        .where((item) => !pinnedMids.contains(item.mid))
        .toList();
    final targetWidth = collapsed
        ? DesktopFollowRail.collapsedWidth
        : DesktopFollowRail.expandedWidth;
    return AnimatedContainer(
      duration: DesktopMotion.durationOf(
        context,
        collapsed ? DesktopMotion.exit : DesktopMotion.enter,
      ),
      curve: DesktopMotion.curve,
      width: targetWidth,
      foregroundDecoration: BoxDecoration(
        border: Border(
          right: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.25),
          ),
        ),
      ),
      // Lay out the row contents at their settled width, then reveal them
      // within the animated edge. This avoids overflow at intermediate sizes
      // while keeping the scrollable and pinned items mounted.
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: targetWidth,
          maxWidth: targetWidth,
          child: Column(
            children: [
              SizedBox(
                height: 40,
                child: Row(
                  children: [
                    if (!collapsed) ...[
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          context.l10n.mineFollowing,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ] else
                      const Spacer(),
                    IconButton(
                      tooltip: widget.forceCollapsed
                          ? context.l10n.desktopFollowingList
                          : collapsed
                          ? context.l10n.desktopFollowingExpand
                          : context.l10n.desktopFollowingCollapse,
                      onPressed: widget.forceCollapsed
                          ? null
                          : _toggleCollapsed,
                      visualDensity: VisualDensity.compact,
                      iconSize: 18,
                      icon: Icon(
                        collapsed
                            ? Icons.keyboard_double_arrow_right
                            : Icons.keyboard_double_arrow_left,
                      ),
                    ),
                    if (collapsed) const Spacer() else const SizedBox(width: 6),
                  ],
                ),
              ),
              Expanded(
                child: NotificationListener<ScrollMetricsNotification>(
                  onNotification: (event) {
                    if (event.depth == 0) _queueFill();
                    return false;
                  },
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (notification) {
                      if (notification.depth == 0 &&
                          notification.metrics.extentAfter < 160 &&
                          notification is ScrollUpdateNotification &&
                          _canPage) {
                        if ((notification.scrollDelta ?? 0) > 0) _autoPages = 0;
                        _queueFill();
                      }
                      return false;
                    },
                    child: CustomScrollView(
                      key: const PageStorageKey('desktop-follow-rail'),
                      controller: _scroll,
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverToBoxAdapter(
                          child: _allUpdates(context, collapsed),
                        ),
                        if (_pinned.isNotEmpty) ...[
                          SliverToBoxAdapter(
                            child: _sectionTitle(
                              context,
                              context.l10n.commonPin,
                              null,
                              collapsed,
                              leading: Icons.push_pin_outlined,
                            ),
                          ),
                          SliverReorderableList(
                            key: ValueKey(_pinOwner),
                            itemCount: _pinned.length,
                            onReorderItem: _reorderPins,
                            itemBuilder: (context, index) {
                              final saved = _pinned[index];
                              return _author(
                                context,
                                currentAuthors[saved.mid] ?? saved,
                                collapsed,
                                key: ValueKey(saved.mid),
                                pinIndex: index,
                              );
                            },
                          ),
                        ],
                        if (liveItems.isNotEmpty) ...[
                          SliverToBoxAdapter(
                            child: _sectionTitle(
                              context,
                              context.l10n.liveNow,
                              liveItems.length,
                              collapsed,
                              leading: Icons.sensors,
                            ),
                          ),
                          SliverList.builder(
                            itemCount: liveItems.length,
                            itemBuilder: (context, index) => _author(
                              context,
                              liveItems[index],
                              collapsed,
                              isLive: true,
                            ),
                          ),
                        ],
                        if (upItems.isNotEmpty) ...[
                          SliverToBoxAdapter(
                            child: _sectionTitle(
                              context,
                              context.l10n.desktopFollowingRecent,
                              null,
                              collapsed,
                            ),
                          ),
                          SliverList.builder(
                            itemCount: upItems.length,
                            itemBuilder: (context, index) =>
                                _author(context, upItems[index], collapsed),
                          ),
                        ],
                        if (widget.isLoading)
                          const SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.all(16),
                              child: Center(
                                child: SizedBox.square(
                                  dimension: 18,
                                  child: GlassMotion.dots(),
                                ),
                              ),
                            ),
                          ),
                        if (widget.hasError)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Center(
                                child: IconButton(
                                  tooltip: context.l10n.desktopFollowingReload,
                                  onPressed: widget.onRetry,
                                  icon: const Icon(Icons.refresh, size: 20),
                                ),
                              ),
                            ),
                          ),
                        if (_canPage)
                          SliverToBoxAdapter(
                            child: Center(
                              child: IconButton(
                                key: const ValueKey('follow-rail-continue'),
                                tooltip: context.l10n.commonContinue,
                                onPressed: () {
                                  _autoPages = 0;
                                  widget.onLoadMore?.call();
                                },
                                icon: const Icon(Icons.expand_more),
                              ),
                            ),
                          ),
                        const SliverToBoxAdapter(child: SizedBox(height: 16)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _allUpdates(BuildContext context, bool collapsed) {
    final colors = Theme.of(context).colorScheme;
    return _row(
      context,
      label: context.l10n.feedAllUpdates,
      collapsed: collapsed,
      selected: widget.selectedMid == -1,
      onTap: () => widget.onSelectUp(-1),
      avatar: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: colors.primary.withValues(alpha: 0.14),
        ),
        child: SizedBox.square(
          dimension: 32,
          child: Icon(
            Icons.dynamic_feed_outlined,
            size: 19,
            color: colors.primary,
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(
    BuildContext context,
    String title,
    int? count,
    bool collapsed, {
    IconData? leading,
  }) {
    final colors = Theme.of(context).colorScheme;
    if (collapsed) {
      return Tooltip(
        message: count == null ? title : '$title · $count',
        child: SizedBox(
          height: 30,
          child: Center(
            child: leading != null
                ? Icon(leading, size: 16, color: colors.primary)
                : SizedBox(
                    width: 20,
                    child: Divider(color: colors.outlineVariant),
                  ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 14, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          if (count != null)
            Text(
              '$count',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }

  Widget _author(
    BuildContext context,
    UpItem item,
    bool collapsed, {
    Key? key,
    int? pinIndex,
    bool isLive = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    final label = item.uname ?? '${item.mid}';
    Widget avatar = Stack(
      clipBehavior: Clip.none,
      children: [
        NetworkImgLayer(
          src: item.face,
          width: 32,
          height: 32,
          type: .avatar,
        ),
        if (isLive || item.hasUpdate == true)
          Positioned(
            top: isLive ? null : 0,
            bottom: isLive ? 0 : null,
            right: 0,
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isLive ? const Color(0xFFEF657C) : colors.primary,
                border: Border.all(color: colors.surface, width: 1.5),
              ),
            ),
          ),
      ],
    );
    if (item.mid > 0) {
      avatar = DesktopAuthorHoverCard(
        key: ValueKey((_pinOwner, item.mid)),
        mid: item.mid,
        name: label,
        face: item.face,
        child: avatar,
      );
    }
    Widget row = _row(
      context,
      label: label,
      collapsed: collapsed,
      selected: !isLive && widget.selectedMid == item.mid,
      onTap: isLive
          ? () => widget.onOpenLive(item as LiveUserItem)
          : () => _select(item),
      onSecondaryTapUp: (details) =>
          _showPinMenu(context, item, details.globalPosition),
      avatar: avatar,
      showTooltip: false,
      trailing: pinIndex == null || collapsed
          ? null
          : ReorderableDragStartListener(
              index: pinIndex,
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 10,
                  ),
                  child: Icon(
                    Icons.drag_indicator,
                    size: 16,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
    );
    if (pinIndex != null && collapsed) {
      row = ReorderableDelayedDragStartListener(index: pinIndex, child: row);
    }
    return KeyedSubtree(key: key, child: row);
  }

  Widget _row(
    BuildContext context, {
    required String label,
    required Widget avatar,
    required bool collapsed,
    required bool selected,
    required VoidCallback onTap,
    GestureTapUpCallback? onSecondaryTapUp,
    bool showTooltip = true,
    Widget? trailing,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    Widget row = Material(
      color: selected
          ? colors.primary.withValues(alpha: 0.12)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          height: 44,
          child: Row(
            mainAxisAlignment: collapsed
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: [
              if (!collapsed) const SizedBox(width: 8),
              avatar,
              if (!collapsed) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: selected ? colors.primary : colors.onSurface,
                      fontWeight: selected ? FontWeight.w600 : null,
                    ),
                  ),
                ),
                trailing ?? const SizedBox(width: 10),
              ],
            ],
          ),
        ),
      ),
    );
    if (showTooltip) row = Tooltip(message: label, child: row);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Semantics(
        label: collapsed ? label : null,
        child: GestureDetector(onSecondaryTapUp: onSecondaryTapUp, child: row),
      ),
    );
  }
}
