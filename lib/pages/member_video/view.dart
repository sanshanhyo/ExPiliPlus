import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/pages/member_video/mobile_upload_orders.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart';
import 'package:ex_piliplus/common/widgets/sliver/sliver_floating_header.dart';
import 'package:ex_piliplus/common/widgets/video_card/desktop_video_thumbnail.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/member/archive_order_type_app.dart';
import 'package:ex_piliplus/models/common/member/contribute_type.dart';
import 'package:ex_piliplus/models_new/space/space_archive/item.dart';
import 'package:ex_piliplus/pages/common/fab_mixin.dart';
import 'package:ex_piliplus/pages/member/controller.dart';
import 'package:ex_piliplus/pages/member_video/controller.dart';
import 'package:ex_piliplus/pages/member_video/widgets/video_card_h_member_video.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/grid.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';

class MemberVideo extends StatefulWidget {
  const MemberVideo({
    super.key,
    required this.type,
    required this.heroTag,
    required this.mid,
    this.seasonId,
    this.seriesId,
    this.title,
    this.isSingle = false,
    this.categoryBuilder,
  });

  final ContributeType type;
  final String? heroTag;
  final int mid;
  final int? seasonId;
  final int? seriesId;
  final String? title;
  final bool isSingle;
  final Widget Function(int?)? categoryBuilder;

  @override
  State<MemberVideo> createState() => _MemberVideoState();
}

class _MemberVideoState extends State<MemberVideo>
    with
        AutomaticKeepAliveClientMixin,
        GridMixin,
        SingleTickerProviderStateMixin,
        BaseFabMixin,
        LazyFabMixin {
  @override
  bool get wantKeepAlive => true;

  late final MemberVideoCtr _initial;
  MobileUploadOrders? _orders;
  MemberVideoCtr get _controller => _orders?.visible ?? _initial;

  bool _vertical = PlatformUtils.isDesktop;
  late final _verticalGrid = SliverGridDelegateWithExtentAndRatio(
    maxCrossAxisExtent: Grid.smallCardWidth,
    mainAxisSpacing: 10,
    mainAxisExtent: 98,
    childAspectRatio: PlatformUtils.isDesktop
        ? DesktopVideoThumbnail.ratio
        : Style.aspectRatio,
  );

  void _jumpToIndex(int index) {
    final layout = _vertical
        ? _verticalGrid.layoutCache
        : gridDelegate.layoutCache;
    if (layout == null) return;
    final scrollOffset = layout.getGeometryForChildIndex(index).scrollOffset;
    try {
      final state = Get.find<MemberController>(
        tag: widget.heroTag,
      ).scrollKey.currentState;
      if (state != null && state.mounted) {
        state.innerNestedPositions.first.localJumpTo(scrollOffset);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('jump error: $e');
    }
  }

  @override
  void initState() {
    super.initState();
    final member = Get.find<MemberController>(tag: widget.heroTag);
    MemberVideoCtr create(ArchiveOrderTypeApp order) {
      final tag =
          '${widget.heroTag}${widget.type.name}${widget.seasonId}${widget.seriesId}';
      final controller = Get.put(
        MemberVideoCtr(
          type: widget.type,
          mid: widget.mid,
          seasonId: widget.seasonId,
          seriesId: widget.seriesId,
          username: member.username,
          title: widget.title,
        )..order = order,
        tag: order == .click ? '$tag-popular' : tag,
      );
      if (controller.isVideo && PlatformUtils.isMobile) {
        controller.fromViewAid = member.fromViewAid;
      }
      return controller;
    }

    _initial = create(.pubdate);
    if (widget.categoryBuilder != null && _initial.isVideo) {
      _orders = MobileUploadOrders(
        _initial,
        create,
        onFailure: () {
          if (mounted) {
            SmartDialog.showToast(context.l10n.commonResourceLoadFailed);
          }
        },
      );
    }
  }

  @override
  void dispose() {
    _orders?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    if (widget.categoryBuilder == null) {
      return _withLocate(
        _buildList(theme, _controller),
        MediaQuery.viewPaddingOf(context),
      );
    }
    final orders = _orders;
    if (orders == null) return _mobileContent(theme);
    return ListenableBuilder(
      listenable: orders,
      builder: (context, _) => _mobileContent(theme),
    );
  }

  Widget _mobileContent(ThemeData theme) {
    final controller = _controller;
    final effects = VisualEffects.of(context);
    final instant =
        effects.lightweight || MediaQuery.disableAnimationsOf(context);
    final list = KeyedSubtree(
      key: ObjectKey(controller),
      child: _buildList(theme, controller),
    );
    return Column(
      children: [
        Obx(() {
          // Metadata and the sorted list are published atomically.
          final loaded = controller.loadingState.value.isSuccess;
          final orders = _orders;
          final play = controller.episodicButton;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: widget.categoryBuilder!(controller.count),
                  ),
                ),
                if (orders?.showLoading == true)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: GlassMotion.dots(size: 23),
                  ),
                if (loaded && play?.uri?.isNotEmpty == true)
                  IconButton(
                    tooltip: play!.text ?? context.l10n.commonPlayAll,
                    onPressed: controller.toViewPlayAll,
                    style: IconButton.styleFrom(
                      fixedSize: const Size.square(44),
                      padding: EdgeInsets.zero,
                    ),
                    icon: GlassSurface(
                      level: GlassLevel.light,
                      radius: 17,
                      child: SizedBox.square(
                        dimension: 32,
                        child: Icon(
                          Icons.play_arrow_rounded,
                          size: 22,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: 6),
                if (orders != null)
                  MemberUploadSort(
                    order: orders.selected,
                    onSelected: orders.select,
                  )
                else
                  _buildSortBtn(theme),
              ],
            ),
          );
        }),
        Expanded(
          child: _withLocate(
            instant || _orders == null
                ? list
                : AnimatedSwitcher(
                    duration: effects.duration(165),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    layoutBuilder: (current, outgoing) => Stack(
                      fit: StackFit.expand,
                      children: [
                        if (outgoing.isNotEmpty)
                          IgnorePointer(
                            child: ExcludeSemantics(child: outgoing.last),
                          ),
                        ?current,
                      ],
                    ),
                    child: list,
                  ),
            MediaQuery.viewPaddingOf(context),
          ),
        ),
      ],
    );
  }

  Widget _buildList(ThemeData theme, MemberVideoCtr controller) {
    final padding = MediaQuery.viewPaddingOf(context);
    final child = refreshIndicator(
      onRefresh: () async {
        final count = controller.loadingState.value.dataOrNull?.length;
        await controller.onRefresh();
        if (controller == _controller &&
            controller.isLocating.value &&
            mounted) {
          final newCount = controller.loadingState.value.dataOrNull?.length;
          if (count != null && newCount != null && newCount > count) {
            SchedulerBinding.instance.addPostFrameCallback((_) {
              if (mounted && controller == _controller) {
                _jumpToIndex(newCount - count);
              }
            });
          }
        }
      },
      child: CustomScrollView(
        key: widget.categoryBuilder == null
            ? null
            : PageStorageKey((
                widget.heroTag,
                widget.type,
                widget.seasonId,
                widget.seriesId,
                controller.order,
              )),
        physics: ReloadScrollPhysics(controller: controller),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.only(bottom: padding.bottom + 100),
            sliver: Obx(
              () =>
                  _buildBody(theme, controller.loadingState.value, controller),
            ),
          ),
        ],
      ),
    );
    return child;
  }

  Widget _withLocate(Widget child, EdgeInsets padding) {
    final controller = _controller;
    if (controller.isVideo && controller.fromViewAid?.isNotEmpty == true) {
      return Stack(
        clipBehavior: Clip.none,
        children: [
          fabAnimWrapper(child: child),
          Obx(
            () => !controller.isLocating.value
                ? Positioned(
                    right: kFloatingActionButtonMargin,
                    bottom: 0,
                    child: SlideTransition(
                      position: fabAnimation,
                      child: Padding(
                        padding: .only(
                          bottom: padding.bottom + kFloatingActionButtonMargin,
                        ),
                        child: FloatingActionButton.extended(
                          onPressed: () {
                            final fromViewAid = controller.fromViewAid;
                            controller.isLocating.value = true;
                            final locatedIndex =
                                controller.loadingState.value.dataOrNull
                                    ?.indexWhere(
                                      (i) => i.param == fromViewAid,
                                    ) ??
                                -1;
                            if (locatedIndex == -1) {
                              controller
                                ..lastAid = fromViewAid
                                ..reload = true
                                ..page = 0
                                ..loadingState.value = LoadingState.loading()
                                ..queryData();
                            } else {
                              _jumpToIndex(locatedIndex);
                            }
                          },
                          label: Text(context.l10n.memberLocateLastWatched),
                        ),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      );
    }
    return child;
  }

  @override
  Widget get gridSkeleton => SliverPadding(
    padding: widget.isSingle ? const EdgeInsets.only(top: 7) : EdgeInsets.zero,
    sliver: super.gridSkeleton,
  );

  Widget _buildBody(
    ThemeData theme,
    LoadingState<List<SpaceArchiveItem>?> loadingState,
    MemberVideoCtr controller,
  ) {
    return switch (loadingState) {
      Loading() => gridSkeleton,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverMainAxisGroup(
                slivers: [
                  if (widget.categoryBuilder == null) _buildHeader(theme),
                  SliverGrid.builder(
                    gridDelegate: _vertical ? _verticalGrid : gridDelegate,
                    itemBuilder: (context, index) {
                      if (widget.type != .season &&
                          index == response.length - 1) {
                        if (controller == _controller) controller.onLoadMore();
                      }
                      return VideoCardHMemberVideo(
                        videoItem: response[index],
                        vertical: _vertical,
                        fromViewAid: controller.fromViewAid,
                      );
                    },
                    itemCount: response.length,
                  ),
                ],
              )
            : HttpError(onReload: controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }

  Widget _buildHeader(ThemeData theme) {
    return SliverFloatingHeaderWidget(
      backgroundColor: theme.colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 2.5, 8, 2.5),
        child: Row(
          children: [
            ?_buildCount(),
            ?_buildEpisodeBtn(theme),
            const Spacer(),
            if (PlatformUtils.isDesktop)
              IconButton(
                iconSize: 19,
                tooltip: _vertical
                    ? context.l10n.desktopSettingsListLayout
                    : context.l10n.desktopSettingsGridLayout,
                onPressed: () => setState(() => _vertical = !_vertical),
                icon: Icon(
                  _vertical
                      ? Icons.view_list_outlined
                      : Icons.grid_view_rounded,
                ),
              ),
            _buildSortBtn(theme),
          ],
        ),
      ),
    );
  }

  Widget? _buildCount() {
    final count = _controller.count;
    if (count != null) {
      return Text(
        context.l10n.videoCount(count),
        style: const TextStyle(fontSize: 13),
      );
    }
    return null;
  }

  Widget? _buildEpisodeBtn(ThemeData theme) {
    final episodicButton = _controller.episodicButton;
    if (episodicButton?.uri?.isNotEmpty ?? false) {
      return Padding(
        padding: EdgeInsets.only(
          left: _controller.count != null ? 6 : 0,
        ),
        child: TextButton.icon(
          style: Style.buttonStyle,
          onPressed: _controller.toViewPlayAll,
          icon: Icon(
            Icons.play_circle_outline_rounded,
            size: 16,
            color: theme.colorScheme.secondary,
          ),
          label: Text(
            episodicButton?.text ?? context.l10n.commonPlayAll,
            style: TextStyle(
              fontSize: 13,
              color: theme.colorScheme.secondary,
            ),
          ),
        ),
      );
    }
    return null;
  }

  Widget _buildSortBtn(ThemeData theme) {
    return TextButton.icon(
      style: Style.buttonStyle,
      onPressed: _controller.queryBySort,
      icon: Icon(
        Icons.sort,
        size: 16,
        color: theme.colorScheme.secondary,
      ),
      label: Text(
        _controller.isVideo ? _controller.order.label : _controller.sort.label,
        style: TextStyle(
          fontSize: 13,
          color: theme.colorScheme.secondary,
        ),
      ),
    );
  }
}

class MemberUploadSort extends StatelessWidget {
  const MemberUploadSort({
    super.key,
    required this.order,
    required this.onSelected,
  });

  final ArchiveOrderTypeApp order;
  final ValueChanged<ArchiveOrderTypeApp> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    return SizedBox(
      height: 44,
      width: zh ? 112 : 134,
      child: Stack(
        children: [
          Positioned.fill(
            top: 6,
            bottom: 6,
            child: GlassSurface(
              level: GlassLevel.light,
              padding: const EdgeInsets.all(3),
              child: AnimatedAlign(
                alignment: order == .pubdate
                    ? AlignmentDirectional.centerStart
                    : AlignmentDirectional.centerEnd,
                duration: VisualEffects.of(context).duration(180),
                curve: Curves.easeOutCubic,
                child: FractionallySizedBox(
                  widthFactor: .5,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      color: colors.primary.withValues(alpha: .18),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final value in ArchiveOrderTypeApp.values)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: value == order,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelected(value),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              value == .pubdate
                                  ? (zh ? '最新' : 'Latest')
                                  : (zh ? '热门' : 'Popular'),
                              style: TextStyle(
                                fontSize: 13,
                                color: value == order
                                    ? colors.primary
                                    : colors.onSurfaceVariant,
                                fontWeight: value == order
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
