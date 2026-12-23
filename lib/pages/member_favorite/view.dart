import 'package:ex_piliplus/common/skeleton/video_card_h.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/common/widgets/sliver/sliver_pinned_header.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/space/space_fav/data.dart';
import 'package:ex_piliplus/pages/member_favorite/controller.dart';
import 'package:ex_piliplus/pages/member_favorite/widget/item.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/grid.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ex_piliplus/common/sliver_single_child_delegate.dart';
import 'package:get/get.dart';

class MemberFavorite extends StatefulWidget {
  const MemberFavorite({
    super.key,
    required this.heroTag,
    required this.mid,
  });

  final String? heroTag;
  final int mid;

  @override
  State<MemberFavorite> createState() => _MemberFavoriteState();
}

class _MemberFavoriteState extends State<MemberFavorite>
    with AutomaticKeepAliveClientMixin, GridMixin {
  @override
  bool get wantKeepAlive => true;

  late final MemberFavoriteCtr _controller;

  @override
  void initState() {
    super.initState();
    _controller = Get.put(
      MemberFavoriteCtr(mid: widget.mid),
      tag: widget.heroTag,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    return refreshIndicator(
      isClampingScrollPhysics: true,
      onRefresh: _controller.onRefresh,
      child: CustomScrollView(
        physics: _FavScrollPhysics(controller: _controller),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
            ),
            sliver: Obx(
              () => _buildBody(theme, _controller.loadingState.value),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    ThemeData theme,
    LoadingState<List<SpaceFavData>?> loadingState,
  ) {
    return switch (loadingState) {
      Loading() => SliverPadding(
        padding: const EdgeInsets.only(top: 7),
        sliver: SliverGrid(
          gridDelegate: gridDelegate,
          delegate: const SliverSingleChildDelegate(
            count: 10,
            child: VideoCardHSkeleton(),
          ),
        ),
      ),
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? SliverMainAxisGroup(
                slivers: [
                  _buildItem(
                    theme,
                    data: _controller.favState,
                    isEnd: _controller.favEnd,
                    isFav: true,
                  ),
                  _buildItem(
                    theme,
                    data: _controller.subState,
                    isEnd: _controller.subEnd,
                    isFav: false,
                  ),
                ],
              )
            : HttpError(onReload: _controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _controller.onReload,
      ),
    };
  }

  Widget _buildItem(
    ThemeData theme, {
    required Rx<SpaceFavData> data,
    required RxBool isEnd,
    required bool isFav,
  }) {
    return SliverMainAxisGroup(
      slivers: [
        SliverPinnedHeader(
          child: Material(
            color: theme.colorScheme.surface,
            child: Builder(
              builder: (context) {
                return InkWell(
                  onTap: () {
                    _controller.setExpand(isFav);
                    (context as Element).markNeedsBuild();
                    data.refresh();
                    if (!isEnd.value) {
                      isEnd.refresh();
                    }
                  },
                  child: Padding(
                    padding: const .symmetric(horizontal: 12, vertical: 10),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          WidgetSpan(
                            alignment: .middle,
                            child: Icon(
                              _controller.isExpand(isFav)
                                  ? Icons.expand_less
                                  : Icons.expand_more,
                              color: theme.colorScheme.outline,
                            ),
                          ),
                          TextSpan(
                            text: ' ${data.value.name}',
                            style: const TextStyle(fontSize: 14),
                          ),
                          TextSpan(
                            text: ' ${data.value.mediaListResponse?.count}',
                            style: TextStyle(
                              fontSize: 13,
                              color: theme.colorScheme.outline,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        Obx(() {
          final list = data.value.mediaListResponse?.list;
          if (!_controller.isExpand(isFav)) {
            return const SliverToBoxAdapter();
          }
          if (list != null && list.isNotEmpty) {
            Widget buildItem(BuildContext context, int index) {
              final item = list[index];
              return MemberFavItem(
                item: item,
                mobileTag: PlatformUtils.isMobile
                    ? 'member-folder-${widget.heroTag}-$isFav-${item.id}-$index'
                    : null,
                onDelete: (deleted) {
                  if (deleted == true) {
                    data
                      ..value.mediaListResponse?.list?.remove(item)
                      ..refresh();
                  }
                },
              );
            }

            if (PlatformUtils.isMobile) {
              return LibrarySliver(
                layout: LibraryLayout.grid,
                gridCaptionExtent:
                    MediaQuery.textScalerOf(context).scale(15) * 3.8 + 18,
                itemCount: list.length,
                itemBuilder: buildItem,
              );
            }
            return SliverGrid.builder(
              gridDelegate: gridDelegate,
              itemCount: list.length,
              itemBuilder: buildItem,
            );
          }
          return const SliverToBoxAdapter();
        }),
        Obx(
          () => isEnd.value || !_controller.isExpand(isFav)
              ? const SliverToBoxAdapter()
              : SliverToBoxAdapter(child: _buildLoadMoreItem(theme, isFav)),
        ),
      ],
    );
  }

  Widget _buildLoadMoreItem(ThemeData theme, bool isFav) {
    return Padding(
      padding: const .only(top: 7),
      child: InkWell(
        onTap: () {
          if (isFav) {
            _controller.userFavFolder();
          } else {
            _controller.userSubFolder();
          }
        },
        child: Container(
          height: 40,
          alignment: .center,
          child: Text(
            context.l10n.commonViewMore,
            textAlign: TextAlign.center,
            style: TextStyle(color: theme.colorScheme.primary),
          ),
        ),
      ),
    );
  }
}

class _FavScrollPhysics extends AlwaysScrollableScrollPhysics {
  const _FavScrollPhysics({super.parent, required this.controller});

  final MemberFavoriteCtr controller;

  @override
  _FavScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return _FavScrollPhysics(
      parent: buildParent(ancestor),
      controller: controller,
    );
  }

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    if (controller.flag) {
      controller.flag = false;
      return 0;
    }
    return super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
  }
}
