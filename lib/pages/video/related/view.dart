import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/video_card/video_card_h.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/model_hot_video_item.dart';
import 'package:ex_piliplus/pages/video/related/controller.dart';
import 'package:ex_piliplus/utils/extension/get_ext.dart';
import 'package:ex_piliplus/utils/grid.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class RelatedVideoPanel extends StatefulWidget {
  const RelatedVideoPanel({
    super.key,
    required this.heroTag,
    this.mobile = false,
  });
  final bool mobile;
  final String heroTag;
  @override
  State<RelatedVideoPanel> createState() => _RelatedVideoPanelState();
}

class _RelatedVideoPanelState extends State<RelatedVideoPanel>
    with GridMixin, LibraryLayoutMixin<RelatedVideoPanel> {
  @override
  String get libraryKey => 'videoRelated';

  late final RelatedController _relatedController;

  @override
  void initState() {
    super.initState();
    _relatedController = Get.putOrFind(
      RelatedController.new,
      tag: widget.heroTag,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.only(top: 7, bottom: 100),
      sliver: Obx(() => _buildBody(_relatedController.loadingState.value)),
    );
  }

  Widget _buildBody(LoadingState<List<HotVideoItemModel>?> loadingState) {
    return switch (loadingState) {
      Loading() => gridSkeleton,
      Success(:final response) when response != null && response.isNotEmpty =>
        _videos(response),
      Success() => const SliverToBoxAdapter(),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: _relatedController.onReload,
      ),
    };
  }

  Widget _videos(List<HotVideoItemModel> videos) {
    final layout = widget.mobile ? libraryLayout : null;
    Widget itemBuilder(BuildContext context, int index) {
      final video = videos[index];
      return VideoCardH(
        videoItem: video,
        libraryLayout: layout,
        onRemove: () {
          final current = _relatedController.loadingState.value.dataOrNull;
          if (current != null && current.remove(video)) {
            _relatedController.loadingState.refresh();
          }
        },
      );
    }

    if (layout == null) {
      return SliverGrid.builder(
        gridDelegate: gridDelegate,
        itemBuilder: itemBuilder,
        itemCount: videos.length,
      );
    }
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 14, end: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.videoRelatedVideos,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                libraryLayoutButton(),
              ],
            ),
          ),
        ),
        LibrarySliver(
          layout: layout,
          itemCount: videos.length,
          itemBuilder: itemBuilder,
        ),
      ],
    );
  }
}
