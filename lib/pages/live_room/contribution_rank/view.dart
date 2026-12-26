import 'package:ex_piliplus/pages/member/widget/mobile_member_shell.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart';
import 'package:ex_piliplus/common/widgets/view_sliver_safe_area.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/live/live_contribution_rank_type.dart';
import 'package:ex_piliplus/models_new/live/live_contribution_rank/item.dart';
import 'package:ex_piliplus/pages/live_room/contribution_rank/controller.dart';
import 'package:ex_piliplus/pages/member/widget/medal_widget.dart';
import 'package:ex_piliplus/utils/color_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/scroll_controller_ext.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';

import 'package:get/get.dart';

class ContributionRankPanel extends StatefulWidget {
  const ContributionRankPanel({
    super.key,
    required this.ruid,
    required this.roomId,
  });

  final Object ruid;
  final Object roomId;

  @override
  State<ContributionRankPanel> createState() => _ContributionRankPanelState();
}

class _ContributionRankPanelState extends State<ContributionRankPanel>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: LiveContributionRankType.values.length,
      vsync: this,
      animationDuration: PlatformUtils.isMobile
          ? VisualEffects.read(context).duration(230)
          : null,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mobile = PlatformUtils.isMobile;
    final effects = VisualEffects.of(context);
    final colors = ColorScheme.of(context);
    return Column(
      children: [
        if (mobile)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              context.l10n.liveRoomRanking,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        SizedBox(
          height: 45,
          child: TabBar(
            controller: _tabController,
            isScrollable: mobile,
            tabAlignment: mobile ? TabAlignment.center : null,
            padding: mobile ? const EdgeInsets.symmetric(horizontal: 8) : null,
            labelPadding: mobile
                ? const EdgeInsets.symmetric(horizontal: 15)
                : null,
            indicatorSize: mobile ? TabBarIndicatorSize.tab : null,
            dividerHeight: mobile ? 0 : null,
            indicator: mobile
                ? MobileProfileIndicator(
                    const AlwaysStoppedAnimation<double>(1),
                    colors.onSurface,
                    !effects.blur || MediaQuery.highContrastOf(context),
                  )
                : null,
            labelColor: mobile ? colors.onSurface : null,
            unselectedLabelColor: mobile ? colors.onSurfaceVariant : null,
            tabs: LiveContributionRankType.values
                .map((e) => Tab(text: e.localizedTitle(context.l10n)))
                .toList(),
            dividerColor: Theme.of(
              context,
            ).colorScheme.outline.withValues(alpha: 0.3),
            onTap: (index) {
              if (!_tabController.indexIsChanging) {
                Get.find<ContributionRankController>(
                  tag:
                      '${widget.roomId}${LiveContributionRankType.values[index].name}',
                ).scrollController.animToTop();
              }
            },
          ),
        ),
        Expanded(
          child: tabBarView(
            controller: _tabController,
            children: LiveContributionRankType.values
                .map(
                  (e) => _ContributionRankType(
                    ruid: widget.ruid,
                    roomId: widget.roomId,
                    type: e,
                  ),
                )
                .toList(),
          ),
        ),
      ],
    );
  }
}

class _ContributionRankType extends StatefulWidget {
  const _ContributionRankType({
    required this.ruid,
    required this.roomId,
    required this.type,
  });

  final Object ruid;
  final Object roomId;
  final LiveContributionRankType type;

  @override
  State<_ContributionRankType> createState() => _ContributionRankTypeState();
}

class _ContributionRankTypeState extends State<_ContributionRankType>
    with AutomaticKeepAliveClientMixin {
  late final ContributionRankController _controller;

  @override
  void initState() {
    super.initState();
    _controller = Get.put(
      ContributionRankController(
        ruid: widget.ruid,
        roomId: widget.roomId,
        type: widget.type,
      ),
      tag: '${widget.roomId}${widget.type.name}',
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final showScore = widget.type == .online_rank;
    return Material(
      type: .transparency,
      child: refreshIndicator(
        onRefresh: _controller.onRefresh,
        child: CustomScrollView(
          controller: _controller.scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            ViewSliverSafeArea(
              sliver: Obx(
                () => _buildBody(showScore, _controller.loadingState.value),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    bool showScore,
    LoadingState<List<LiveContributionRankItem>?> state,
  ) {
    return switch (state) {
      Loading() => linearLoading,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? _ranking(response, showScore)
            : HttpError(onReload: _controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _controller.onReload,
      ),
    };
  }

  Widget _ranking(List<LiveContributionRankItem> items, bool showScore) {
    Widget row(BuildContext context, int index) => _Item(
      index: index,
      item: items[index],
      showScore: showScore,
    );
    if (PlatformUtils.isMobile) {
      return SliverList.builder(itemCount: items.length, itemBuilder: row);
    }
    return SliverFixedExtentList.builder(
      itemCount: items.length,
      itemBuilder: row,
      itemExtent: 60,
    );
  }

  @override
  bool get wantKeepAlive => true;
}

class _Item extends StatelessWidget {
  const _Item({
    required this.index,
    required this.item,
    required this.showScore,
  });

  final int index;
  final bool showScore;
  final LiveContributionRankItem item;

  @override
  Widget build(BuildContext context) {
    late final colorScheme = ColorScheme.of(context);
    final mobile = PlatformUtils.isMobile;
    Widget child = Text(
      item.name ?? '',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: mobile
          ? const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)
          : null,
    );
    if (item.uinfoMedal case final uinfoMedal?) {
      try {
        child = Column(
          spacing: 4,
          crossAxisAlignment: .start,
          children: [
            child,
            MedalWidget.fromMedalInfo(
              medal: uinfoMedal,
              padding: MedalWidget.mediumPadding,
            ),
          ],
        );
      } catch (e, s) {
        if (kDebugMode) {
          Utils.reportError(e, s);
        }
      }
    }
    return InkWell(
      onTap: item.uid == null
          ? null
          : () => Get.toNamed('/member?mid=${item.uid}'),
      child: Padding(
        padding: const .only(left: 10, top: 9, bottom: 8, right: 16),
        child: Row(
          spacing: 10,
          children: [
            SizedBox(
              width: 32,
              child: Center(
                child: Text(
                  '${index + 1}',
                  textAlign: .center,
                  textScaler: .noScaling,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: ColourUtils.index2Color(index, colorScheme.outline),
                    fontSize: 16,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ),
            NetworkImgLayer(
              src: item.face,
              width: 42,
              height: 42,
              type: .avatar,
            ),
            Expanded(child: child),
            if (showScore && item.score != null)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 82),
                child: Text(
                  item.score.toString(),
                  textScaler: mobile
                      ? MediaQuery.textScalerOf(context)
                            .clamp(maxScaleFactor: 1.2)
                      : null,
                  style: TextStyle(
                    color: mobile
                        ? colorScheme.onSurfaceVariant
                        : colorScheme.outline,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
