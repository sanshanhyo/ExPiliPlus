import 'package:yuri/pages/dynamics/widgets/author_wheel.dart';

import 'dart:ui' as ui;

import 'package:yuri/common/widgets/visual_effects.dart';
import 'package:yuri/pages/dynamics/widgets/mobile_feed_header.dart';

import 'dart:async' show unawaited;

import 'package:yuri/common/widgets/desktop_motion.dart';
import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/common/widgets/scroll_physics.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/common/dynamic/dynamics_type.dart';
import 'package:yuri/models/common/dynamic/up_panel_position.dart';
import 'package:yuri/models/dynamics/up.dart';
import 'package:yuri/models/common/nav_bar_config.dart';
import 'package:yuri/pages/common/browsing_activity.dart';
import 'package:yuri/pages/common/common_page.dart';
import 'package:yuri/pages/dynamics/controller.dart';
import 'package:yuri/pages/dynamics/desktop_controller.dart';
import 'package:yuri/pages/dynamics/widgets/desktop_dynamics_feed.dart';
import 'package:yuri/pages/dynamics/widgets/desktop_dynamics_header.dart';
import 'package:yuri/pages/dynamics/widgets/desktop_follow_rail.dart';
import 'package:yuri/pages/dynamics/widgets/up_panel.dart';
import 'package:yuri/pages/dynamics_create/view.dart';
import 'package:yuri/pages/dynamics_tab/view.dart';
import 'package:yuri/pages/home/view.dart' show userAvatar;
import 'package:yuri/pages/main/controller.dart';
import 'package:yuri/pages/main/widgets/desktop_shortcut_help.dart';
import 'package:yuri/utils/desktop_browsing_preferences.dart';
import 'package:yuri/utils/desktop_shortcuts.dart';
import 'package:yuri/utils/extension/get_ext.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart' hide DraggableScrollableSheet;
import 'package:get/get.dart';

class DynamicsPage extends StatefulWidget {
  const DynamicsPage({super.key, this.standalone = false});

  final bool standalone;

  @override
  State<DynamicsPage> createState() => _DynamicsPageState();
}

class _DynamicsPageState extends CommonPageState<DynamicsPage>
    with AutomaticKeepAliveClientMixin {
  // A hidden navigation destination can still be opened from a home shelf.
  // Keep its scrolling, author selection and refresh state local to that panel.
  late final _panelTag = widget.standalone
      ? 'dynamics-${identityHashCode(this)}'
      : null;
  late final _dynamicsController = Get.putOrFind(
    DynamicsController.new,
    tag: _panelTag,
  );
  UpPanelPosition get upPanelPosition => _dynamicsController.upPanelPosition;
  late final MainController _mainController = Get.find<MainController>();
  DesktopDynamicsController? _desktopFeedController;
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    if (PlatformUtils.isDesktop) {
      final owner = _dynamicsController;
      _desktopFeedController = Get.putOrFind(
        () => DesktopDynamicsController(
          bannedMids: () => owner.bannedMids,
          clearUnread: () => Get.find<MainController>().setDynCount(),
        ),
        tag: _panelTag,
      );
      _dynamicsController.desktopFeedController = _desktopFeedController;
    }
  }

  bool get _isDesktopVisible =>
      mounted &&
      (widget.standalone ||
          _mainController.navigationBars[_mainController.selectedIndex.value] ==
              NavigationBarType.dynamics);

  Future<void> _refreshDesktopFeed() async {
    _dynamicsController.singleRefresh();
    await _desktopFeedController?.onRefresh();
  }

  void _selectDesktopAuthor(int mid) {
    if (mid == -1 && _desktopFeedController?.selectedMid == -1) {
      _refreshDesktopFeed();
      return;
    }
    _dynamicsController.currentMid = mid;
    _dynamicsController.hostMid = mid;
    final upList = _dynamicsController.loadingState.value.dataOrNull?.upList;
    if (upList != null) {
      for (final item in upList) {
        if (item.mid == mid) item.hasUpdate = false;
      }
      _dynamicsController.loadingState.refresh();
    }
    _desktopFeedController?.selectAuthor(mid);
  }

  @override
  void dispose() {
    if (PlatformUtils.isDesktop) {
      if (identical(
        _dynamicsController.desktopFeedController,
        _desktopFeedController,
      )) {
        _dynamicsController.desktopFeedController = null;
      }
    }
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;

  Widget _createDynamicBtn(ColorScheme colorScheme, {bool isRight = true}) =>
      Container(
        width: 34,
        height: 34,
        margin: isRight ? const .only(right: 10) : const .only(left: 16),
        child: IconButton(
          tooltip: context.l10n.feedCreatePost,
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            backgroundColor: WidgetStatePropertyAll(
              colorScheme.secondaryContainer,
            ),
          ),
          onPressed: () => CreateDynPanel.onCreateDyn(context),
          icon: Icon(
            Icons.add,
            size: 18,
            color: colorScheme.onSecondaryContainer,
          ),
        ),
      );

  Widget upPanelPart(ColorScheme colorScheme) {
    final isTop = upPanelPosition == .top;
    final needBg = upPanelPosition.index > 2;
    return Material(
      type: needBg ? .canvas : .transparency,
      color: needBg ? colorScheme.surface : null,
      child: SizedBox(
        width: isTop ? null : 64,
        height: isTop ? 76 : null,
        child: NotificationListener<ScrollEndNotification>(
          onNotification: (notification) {
            final metrics = notification.metrics;
            if (metrics.pixels >= metrics.maxScrollExtent - 300) {
              _dynamicsController.onLoadMore();
            }
            return false;
          },
          child: Obx(
            () => _buildUpPanel(_dynamicsController.loadingState.value),
          ),
        ),
      ),
    );
  }

  Widget _buildUpPanel(LoadingState<FollowUpModel> upState) {
    return switch (upState) {
      Loading() => const SizedBox.shrink(),
      Success(:final response) => UpPanel(
        upData: response,
        dynamicsController: _dynamicsController,
      ),
      Error() => Center(
        child: IconButton(
          icon: const Icon(Icons.refresh),
          onPressed: _dynamicsController.onReload,
        ),
      ),
    };
  }

  bool get checkPage =>
      _mainController.navigationBars[0] != .dynamics &&
      _mainController.selectedIndex.value == 0;

  @override
  bool onNotificationType1(UserScrollNotification notification) {
    if (checkPage) {
      return false;
    }
    return super.onNotificationType1(notification);
  }

  @override
  bool onNotificationType2(ScrollNotification notification) {
    if (checkPage) {
      return false;
    }
    return super.onNotificationType2(notification);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (PlatformUtils.isDesktop) {
      return DesktopShortcutScope(
        page: .dynamics,
        isVisible: () => _isDesktopVisible,
        onFocusSearch: () =>
            focusDesktopSearch(_searchFocus, _searchController),
        onRefresh: () => unawaited(_refreshDesktopFeed()),
        onBackToTop: () => _desktopFeedController
          ?..cancelReadingRestore()
          ..animateToTop(),
        child: BrowsingActivity(builder: (_, active) => _buildDesktop(active)),
      );
    }
    final colorScheme = ColorScheme.of(context);

    Widget? drawer;
    Widget? endDrawer;

    Widget? leading;
    Widget actions;

    final compact =
        _mainController.usePhoneNavigation && upPanelPosition == .top;
    Widget child = compact
        ? ListenableBuilder(
            listenable: _dynamicsController.tabController,
            builder: (_, _) {
              final filtered = _dynamicsController.currentMid > 0;
              return IndexedStack(
                index: filtered ? 1 : 0,
                children: [
                  TickerMode(
                    enabled: !filtered,
                    child: const DynamicsTabPage(
                      dynamicsType: DynamicsTabType.all,
                      underToolbar: true,
                    ),
                  ),
                  if (_dynamicsController.hostMid > 0)
                    TickerMode(
                      enabled: filtered,
                      child: const DynamicsTabPage(
                        dynamicsType: DynamicsTabType.up,
                        underToolbar: true,
                      ),
                    ),
                ],
              );
            },
          )
        : tabBarView(
            controller: _dynamicsController.tabController,
            children: DynamicsTabType.values
                .map(
                  (e) => DynamicsTabPage(
                    dynamicsType: e,
                    header: !compact && upPanelPosition == .top
                        ? upPanelPart(colorScheme)
                        : null,
                    underToolbar: _mainController.usePhoneNavigation,
                  ),
                )
                .toList(),
          );

    switch (upPanelPosition) {
      case UpPanelPosition.top:
        actions = _createDynamicBtn(colorScheme);
      case .leftFixed:
        child = Row(
          children: [
            SafeArea(bottom: false, child: upPanelPart(colorScheme)),
            Expanded(child: child),
          ],
        );
        actions = _createDynamicBtn(colorScheme);
      case .rightFixed:
        child = Row(
          children: [
            Expanded(child: child),
            SafeArea(bottom: false, child: upPanelPart(colorScheme)),
          ],
        );
        actions = _createDynamicBtn(colorScheme);
      case .leftDrawer:
        drawer = upPanelPart(colorScheme);
        actions = _createDynamicBtn(colorScheme);
        leading = const DrawerButton();
      case .rightDrawer:
        endDrawer = upPanelPart(colorScheme);
        if (!_mainController.usePhoneNavigation) {
          leading = _createDynamicBtn(colorScheme, isRight: false);
        }
        actions = const EndDrawerButton();
    }

    final effects = VisualEffects.of(context);
    final phone = _mainController.usePhoneNavigation;
    final feedBody = compact
        ? AuthorWheel.forFeed(
            owner: _dynamicsController,
            child: onBuild(child),
          )
        : onBuild(child);
    Widget layout(bool large) => Scaffold(
      extendBodyBehindAppBar: phone,
      resizeToAvoidBottomInset: false,
      backgroundColor: Colors.transparent,
      appBar: PreferredSize(
        preferredSize: Size.fromHeight(
          compact ? MobileFeedHeader.heightFor(large) : 50,
        ),
        child: compact
            ? MobileFeedHeader(
                large: large,
                owner: _dynamicsController,
                main: _mainController,
              )
            : SafeArea(
                bottom: false,
                child: ClipRect(
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                    enabled: phone && effects.blur,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            colorScheme.surface.withValues(
                              alpha: effects.opacity(.94),
                            ),
                            colorScheme.surface.withValues(
                              alpha: effects.opacity(.76),
                            ),
                          ],
                        ),
                      ),
                      child: Row(
                        children: [
                          if (_mainController.usePhoneNavigation &&
                              !_mainController.useSideBar &&
                              _mainController.useBottomNav)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(
                                start: 10,
                              ),
                              child: SizedBox.square(
                                dimension: 44,
                                child: Center(
                                  child: userAvatar(
                                    theme: Theme.of(context),
                                    mainController: _mainController,
                                    l10n: context.l10n,
                                    onPressed: _mainController.toMinePage,
                                  ),
                                ),
                              ),
                            ),
                          ?leading,
                          Expanded(
                            child: TabBar(
                              dividerHeight: 0,
                              isScrollable: true,
                              tabAlignment: .start,
                              labelPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              indicatorAnimation: TabIndicatorAnimation.elastic,
                              dividerColor: Colors.transparent,
                              labelColor: colorScheme.primary,
                              indicatorColor: colorScheme.primary,
                              controller: _dynamicsController.tabController,
                              unselectedLabelColor: colorScheme.onSurface,
                              labelStyle:
                                  TabBarTheme.of(context).labelStyle
                                      ?.copyWith(fontSize: 13) ??
                                  const TextStyle(fontSize: 13),
                              tabs: DynamicsTabType.values
                                  .map(
                                    (e) => Tab(
                                      text: e.localizedLabel(context.l10n),
                                    ),
                                  )
                                  .toList(),
                              onTap: (index) {
                                if (!_dynamicsController
                                    .tabController
                                    .indexIsChanging) {
                                  _dynamicsController.animateToTop();
                                }
                              },
                            ),
                          ),
                          if (phone)
                            MobileFeedActions(owner: _dynamicsController),
                          if (!phone || upPanelPosition == .rightDrawer)
                            actions,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
      ),
      drawer: drawer,
      drawerEnableOpenDragGesture: !_mainController.usePhoneNavigation,
      endDrawer: endDrawer,
      body: feedBody,
    );
    return compact
        ? Obx(() => layout(_dynamicsController.largeAvatars.value))
        : layout(false);
  }

  Widget _buildDesktop(bool foreground) {
    final controller = _desktopFeedController!;
    return ListenableBuilder(
      listenable: DesktopBrowsingPreferences.revision,
      builder: (context, _) {
        final showRail = DesktopBrowsingPreferences.followRail;
        return Column(
          children: [
            Obx(() {
              final author = controller.desktopSelectedMid.value;
              final header = DesktopDynamicsHeader(
                searchController: _searchController,
                searchFocus: _searchFocus,
                onCreate: () => CreateDynPanel.onCreateDyn(context),
                onShowAll: !showRail && author != -1
                    ? () => _selectDesktopAuthor(-1)
                    : null,
              );
              if (!widget.standalone) return header;
              final panel = DesktopSidePanelScope.maybeOf(context);
              return Row(
                children: [
                  if (panel == null) const BackButton(),
                  Expanded(child: header),
                  if (panel != null) panel.leading(context),
                ],
              );
            }),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => Row(
                  children: [
                    if (showRail) ...[
                      Obx(() {
                        final state = _dynamicsController.loadingState.value;
                        return DesktopFollowRail(
                          data: state.dataOrNull,
                          selectedMid: controller.desktopSelectedMid.value,
                          onSelectUp: _selectDesktopAuthor,
                          onOpenLive: (item) =>
                              PageUtils.toLiveRoom(item.roomId),
                          active: foreground && _isDesktopVisible,
                          onLoadMore: _dynamicsController.hasMoreAuthors
                              ? _dynamicsController.onLoadMore
                              : null,
                          onRetry: _dynamicsController.onReload,
                          scrollController:
                              _dynamicsController.scrollController,
                          isLoading: state is Loading,
                          hasError: state is Error,
                          forceCollapsed: constraints.maxWidth < 840,
                        );
                      }),
                      VerticalDivider(
                        width: 1,
                        color: ColorScheme.of(context).outline
                            .withValues(alpha: 0.08),
                      ),
                    ],
                    Expanded(
                      key: const ValueKey('desktop-dynamics-feed-slot'),
                      child: Obx(
                        () {
                          final active = foreground && _isDesktopVisible;
                          return DesktopContentMotion(
                            enabled: active,
                            revision: (
                              controller.desktopSelectedMid.value,
                              controller.loadingState.value.runtimeType,
                            ),
                            child: DesktopDynamicsFeed(
                              controller: controller,
                              onRefresh: _refreshDesktopFeed,
                              active: active,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
