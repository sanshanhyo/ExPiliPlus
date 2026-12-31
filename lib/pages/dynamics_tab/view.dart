import 'package:yuri/pages/common/filtered_page_footer.dart';

import 'dart:async';

import 'package:yuri/common/widgets/flutter/refresh_indicator.dart';
import 'package:yuri/common/widgets/loading_widget/http_error.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/common/dynamic/dynamics_type.dart';
import 'package:yuri/models/dynamics/result.dart';
import 'package:yuri/pages/dynamics/controller.dart';
import 'package:yuri/pages/dynamics/widgets/dynamic_panel.dart';
import 'package:yuri/pages/dynamics_tab/controller.dart';
import 'package:yuri/pages/main/controller.dart';
import 'package:yuri/utils/extension/get_ext.dart';

import 'package:yuri/utils/waterfall.dart';
import 'package:get/get.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:material_ui/material_ui.dart';

class DynamicsTabPage extends StatefulWidget {
  const DynamicsTabPage({
    super.key,
    required this.dynamicsType,
    this.header,
    this.underToolbar = false,
  });
  final Widget? header;
  final bool underToolbar;

  final DynamicsTabType dynamicsType;

  @override
  State<DynamicsTabPage> createState() => _DynamicsTabPageState();
}

class _DynamicsTabPageState extends State<DynamicsTabPage>
    with AutomaticKeepAliveClientMixin, DynMixin {
  final dynamicsController = Get.putOrFind(DynamicsController.new);
  late final DynamicsTabController controller;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    final owner = dynamicsController;
    controller = Get.putOrFind(
      () => DynamicsTabController(
        dynamicsType: widget.dynamicsType,
        hostMid: () => owner.hostMid,
        bannedMids: () => owner.bannedMids,
        clearUnread: () => Get.find<MainController>().setDynCount(),
      ),
      tag: widget.dynamicsType.name,
    );
    super.initState();
  }

  Future<void> onRefresh() {
    dynamicsController.singleRefresh();
    return controller.onRefresh();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return refreshIndicator(
      key: controller.refreshKey,
      onRefresh: onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        controller: controller.scrollController,
        slivers: [
          if (widget.underToolbar)
            SliverToBoxAdapter(
              child: SizedBox(height: MediaQuery.paddingOf(context).top),
            ),
          if (widget.header case final header?)
            SliverToBoxAdapter(child: header),
          SliverPadding(
            padding: const EdgeInsets.only(bottom: 100),
            sliver: Obx(() {
              final waterfall = dynamicsController.waterfall.value;
              final body = _buildBody(controller.loadingState.value, waterfall);
              return filteredPageFooter(
                controller,
                waterfall ? body : buildPage(body),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    LoadingState<List<DynamicItemModel>?> loadingState,
    bool waterfall,
  ) {
    return switch (loadingState) {
      Loading() => dynSkeleton,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? waterfall
                  ? SliverMasonryGrid(
                      crossAxisSpacing: 4,
                      gridDelegate: widget.underToolbar
                          ? const SliverSimpleGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                            )
                          : dynGridDelegate,
                      delegate: SliverChildBuilderDelegate(
                        (context, index) =>
                            _itemBuilder(response, index, waterfall),
                        childCount: response.length,
                      ),
                    )
                  : SliverList.builder(
                      itemBuilder: (context, index) =>
                          _itemBuilder(response, index, waterfall),
                      itemCount: response.length,
                    )
            : HttpError(
                scene: GlassScene.dynamicFeed,
                onReload: controller.onReload,
              ),
      Error(:final errMsg) => HttpError(
        scene: GlassScene.dynamicFeed,
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }

  Widget _itemBuilder(List<DynamicItemModel> list, int index, bool waterfall) {
    if (index == list.length - 1) {
      controller.onLoadMore();
    }
    final item = list[index];
    return DynamicPanel(
      item: item,
      mobileWaterfall: waterfall,
      onRemove: (idStr) => controller.onRemove(index, idStr),
      onBlock: () => controller.onBlock(index),
      onUnfold: () => controller.onUnfold(item, index),
    );
  }
}
