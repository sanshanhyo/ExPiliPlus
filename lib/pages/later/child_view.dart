import 'package:yuri/pages/common/filtered_page_footer.dart';
import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/common/widgets/flutter/refresh_indicator.dart';
import 'package:yuri/common/widgets/loading_widget/http_error.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models/common/later_view_type.dart';
import 'package:yuri/models/common/video/source_type.dart';
import 'package:yuri/models_new/later/list.dart';
import 'package:yuri/pages/later/base_controller.dart';
import 'package:yuri/pages/later/controller.dart';
import 'package:yuri/pages/later/widgets/video_card_h_later.dart';
import 'package:yuri/utils/extension/get_ext.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/grid.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class LaterViewChildPage extends StatefulWidget {
  const LaterViewChildPage({
    super.key,
    required this.laterViewType,
    this.layout,
  });

  final LaterViewType laterViewType;
  final LibraryLayout? layout;

  @override
  State<LaterViewChildPage> createState() => _LaterViewChildPageState();
}

class _LaterViewChildPageState extends State<LaterViewChildPage>
    with AutomaticKeepAliveClientMixin, GridMixin {
  late final LaterController _laterController;
  late final _baseCtr = Get.putOrFind(LaterBaseController.new);

  @override
  void initState() {
    super.initState();
    _laterController = Get.put(
      LaterController(widget.laterViewType),
      tag: widget.laterViewType.type.toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return refreshIndicator(
      onRefresh: _laterController.onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        controller: _laterController.scrollController,
        slivers: [
          SliverPadding(
            padding: EdgeInsets.only(
              top: 7,
              bottom:
                  MediaQuery.viewPaddingOf(context).bottom +
                  (widget.layout == null ? 85 : 12),
            ),
            sliver: Obx(
              () => filteredPageFooter(
                _laterController,
                _buildBody(_laterController.loadingState.value),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(LoadingState<List<LaterItemModel>?> loadingState) {
    return switch (loadingState) {
      Loading() => gridSkeleton,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? _entries(response)
            : HttpError(onReload: _laterController.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _laterController.onReload,
      ),
    };
  }

  Widget _entries(List<LaterItemModel> response) {
    Widget buildItem(BuildContext context, int index) {
      if (index == response.length - 1) {
        _laterController.onLoadMore();
      }
      final videoItem = response[index];
      return VideoCardHLater(
        index: index,
        libraryLayout: widget.layout,
        videoItem: videoItem,
        ctr: _laterController,
        onViewLater: (cid) => PageUtils.toVideoPage(
          bvid: videoItem.bvid,
          cid: cid,
          cover: videoItem.pic,
          title: videoItem.title,
          dimension: videoItem.dimension,
          extraArguments: _baseCtr.isPlayAll.value
              ? {
                  'oid': videoItem.aid,
                  'sourceType': SourceType.watchLater,
                  'count':
                      _laterController.baseCtr.counts[LaterViewType.all.index],
                  'favTitle': context.l10n.mineWatchLater,
                  'mediaId': _laterController.mid,
                  'desc': _laterController.asc.value,
                  'isContinuePlaying': index != 0,
                }
              : const {'viewLater': true},
        ),
      );
    }

    final layout = widget.layout;
    if (layout == null) {
      return SliverGrid.builder(
        gridDelegate: gridDelegate,
        itemBuilder: buildItem,
        itemCount: response.length,
      );
    }
    final l10n = context.l10n;
    return SliverMainAxisGroup(
      slivers: [
        if (!_baseCtr.enableMultiSelect.value)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 8, 8),
              child: Row(
                children: [
                  Flexible(
                    flex: 3,
                    child: FilledButton.tonalIcon(
                      onPressed: _laterController.toViewPlayAll,
                      icon: const Icon(Icons.playlist_play_rounded),
                      label: Text(
                        l10n.commonPlayAll,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Spacer(),
                  Flexible(
                    flex: 2,
                    child: glassPopupButton<bool>(
                      tooltip: l10n.commonSort,
                      onSelected: (asc) {
                        if (asc == _laterController.asc.value) return;
                        _laterController.asc.value = asc;
                        _laterController.onReload();
                      },
                      itemBuilder: (_) => [
                        for (final asc in [false, true])
                          CheckedPopupMenuItem(
                            checked: asc == _laterController.asc.value,
                            value: asc,
                            child: Text(
                              asc
                                  ? l10n.laterEarliestAdded
                                  : l10n.laterRecentlyAdded,
                            ),
                          ),
                      ],
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                _laterController.asc.value
                                    ? l10n.laterEarliestAdded
                                    : l10n.laterRecentlyAdded,
                                style: Theme.of(context).textTheme.labelLarge,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const Icon(Icons.unfold_more, size: 18),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        LibrarySliver(
          layout: layout,
          itemCount: response.length,
          itemBuilder: buildItem,
        ),
      ],
    );
  }

  @override
  bool get wantKeepAlive => true;
}
