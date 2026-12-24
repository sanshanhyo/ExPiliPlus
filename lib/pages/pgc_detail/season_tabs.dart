import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/common/widgets/video_card/video_card_h.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/video.dart';
import 'package:ex_piliplus/models/common/video/video_type.dart';
import 'package:ex_piliplus/models/model_hot_video_item.dart';
import 'package:ex_piliplus/models_new/dynamic/dyn_mention/item.dart';
import 'package:ex_piliplus/pages/video/reply/controller.dart';
import 'package:ex_piliplus/pages/video/reply/view.dart';
import 'package:ex_piliplus/pages/video/reply_reply/view.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/id_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// A PGC discussion belongs to its episode aid. A preview has no live
/// VideoDetailController: provide that subject without starting playback.
class _EpisodeComments extends VideoReplyController {
  _EpisodeComments({required super.heroTag, required this.oid});
  @override
  final int oid;
  @override
  int get replyType => VideoType.pgc.replyType;
  @override
  MentionItem? get mentionItem => null;
  @override
  String get sourceId => IdUtils.av2bv(oid);
  @override
  void replyReply(ReplyInfo replyItem, int? id) {
    VideoReplyReplyPanel.toReply(
      oid: oid,
      rootId: replyItem.id.toInt(),
      rpId: id,
      type: replyType,
    );
  }
}

class SeasonReplies extends StatefulWidget {
  const SeasonReplies({super.key, required this.aid});
  final int aid;
  @override
  State<SeasonReplies> createState() => _SeasonRepliesState();
}

class _SeasonRepliesState extends State<SeasonReplies> {
  late final String _tag = 'season-replies-${identityHashCode(this)}';
  @override
  void initState() {
    super.initState();
    Get.put<VideoReplyController>(
      _EpisodeComments(heroTag: _tag, oid: widget.aid),
      tag: _tag,
    );
  }

  @override
  void dispose() {
    Get.delete<VideoReplyController>(tag: _tag);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      VideoReplyPanel(heroTag: _tag, isNested: true);
}

class SeasonRelated extends StatefulWidget {
  const SeasonRelated({super.key, required this.bvid});
  final String bvid;
  @override
  State<SeasonRelated> createState() => _SeasonRelatedState();
}

class _SeasonRelatedState extends State<SeasonRelated>
    with AutomaticKeepAliveClientMixin {
  late Future<LoadingState<List<HotVideoItemModel>?>> _request =
      VideoHttp.relatedVideoList(bvid: widget.bvid);

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder(
      future: _request,
      builder: (context, snapshot) {
        final videos = snapshot.data?.dataOrNull;
        return CustomScrollView(
          key: PageStorageKey('related-${widget.bvid}'),
          slivers: [
            if (snapshot.connectionState != ConnectionState.done)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: GlassMotion.dots()),
                ),
              )
            else if (videos == null || videos.isEmpty)
              HttpError(
                errMsg: snapshot.hasError
                    ? context.l10n.commonServerError
                    : switch (snapshot.data) {
                        Error(:final errMsg) => errMsg,
                        _ => null,
                      },
                onReload: () => setState(() {
                  _request = VideoHttp.relatedVideoList(bvid: widget.bvid);
                }),
              )
            else
              LibrarySliver(
                layout: .list,
                itemCount: videos.length,
                itemBuilder: (_, i) {
                  final video = videos[i];
                  return VideoCardH(
                    videoItem: video,
                    libraryLayout: .list,
                    onRemove: () {
                      if (mounted) setState(() => videos.remove(video));
                    },
                  );
                },
              ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: MediaQuery.viewPaddingOf(context).bottom + 20,
              ),
            ),
          ],
        );
      },
    );
  }
}
