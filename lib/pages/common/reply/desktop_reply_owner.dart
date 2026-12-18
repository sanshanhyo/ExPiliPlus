import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show MainListReply, ReplyInfo;
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/dynamic/dyn_mention/item.dart';
import 'package:ex_piliplus/pages/common/reply/fold/reply_fold_mixin.dart';
import 'package:ex_piliplus/pages/video/reply/comment_plus_one_reply_mixin.dart';
import 'package:ex_piliplus/pages/video/reply/desktop_reply_filters.dart';

/// Shared desktop actions for a comment subject, independent of the player.
mixin DesktopReplyOwner
    on
        BaseReplyFoldMixin<MainListReply>,
        CommentPlusOneReplyMixin<MainListReply> {
  late final desktopFilters = DesktopReplyFilters();
  MentionItem? get mentionItem;
  Future<void> refreshDesktopComments();
  bool get desktopSubjectReady => true;

  @override
  void onRemove(int index, ReplyInfo item, int? subIndex) {
    if (subIndex == null) desktopFilters.received.remove(item.id);
    super.onRemove(index, item, subIndex);
  }

  void addDesktopComment(ReplyInfo? reply) {
    if (reply == null) {
      onReload();
      return;
    }
    final data = loadingState.value.dataOrNull;
    if (data == null) {
      loadingState.value = Success([reply]);
    } else if (data.every((item) => item.id != reply.id)) {
      data.insert(hasUpTop && data.isNotEmpty ? 1 : 0, reply);
      loadingState.refresh();
    } else {
      return;
    }
    if (count.value >= 0) count.value++;
    if (enableCommAntifraud) onCheckReply(reply, isManual: false);
  }
}
