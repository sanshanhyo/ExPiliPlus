import 'package:ex_piliplus/pages/common/reply/desktop_reply_owner.dart';
import 'package:ex_piliplus/pages/video/reply/comment_plus_one_reply_mixin.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/dynamic/dyn_mention/item.dart';
import 'package:ex_piliplus/pages/common/reply/fold/reply_fold_mixin.dart';
import 'package:ex_piliplus/pages/common/reply/reply_controller.dart';
import 'package:ex_piliplus/pages/common/reply/vote/reply_vote_mixin.dart';
import 'package:ex_piliplus/utils/reply_scheme_helper.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';

import 'package:get/get.dart';

mixin DynReplyLocateMixin on MainReplyLocateMixin {
  int? targetSecondRpId; // jump

  @override
  void onAnimRootReply(ReplyInfo rootReply) {
    if (args[secondRpIdKey] case final int secondRpId) {
      args.remove(rootRpIdKey);
      targetRootRpId = rootRpId;
      targetSecondRpId = secondRpId;
    } else {
      super.onAnimRootReply(rootReply);
    }
  }
}

abstract class CommonDynController extends ReplyController<MainListReply>
    with
        ReplyVoteMixin,
        BaseReplyFoldMixin<MainListReply>,
        ReplyFoldMixin,
        CommentPlusOneReplyMixin<MainListReply>,
        DesktopReplyOwner {
  CommonDynController({super.count});

  @override
  MentionItem? get mentionItem => null;

  late final RxBool showTitle = false.obs;

  late final horizontalPreview = Pref.horizontalPreview;
  late final List<double> ratio = Pref.dynamicDetailRatio;

  late final showDynActionBar = Pref.showDynActionBar;

  // Match/music also inherit this base and retain their existing mobile UI.
  bool get desktopReplies => false;
  bool get inlineReplies => desktopReplies;
  late final _subjectReady = false.obs;
  void markReplySubjectReady() {
    if (inlineReplies) _subjectReady.value = true;
  }

  @override
  bool get desktopSubjectReady => _subjectReady.value;

  @override
  bool get scanAiComments => inlineReplies;

  @override
  Set<Int64>? get receivedFoldRootIds =>
      inlineReplies ? desktopFilters.received : null;

  @override
  Future<void> refreshDesktopComments() async {
    if (!desktopSubjectReady || isClosed) return;
    if (scrollController.hasClients) scrollController.jumpTo(0);
    await onReload();
  }

  @override
  Future<void> queryData([bool isRefresh = true]) {
    // For an opus, metadata (including comment ID) can arrive after layout.
    if (inlineReplies) {
      if (!desktopSubjectReady) return Future.value();
    }
    return super.queryData(isRefresh);
  }

  @override
  Future<LoadingState<MainListReply>> customGetData() async {
    final isCurrent = captureReplyRequest();
    final roots = inlineReplies ? <Int64>{} : null;
    final result = await ReplyGrpc.mainList(
      type: replyType,
      oid: oid,
      rpid: rootRpId,
      mode: mode,
      offset: requestOffset,
      receivedRootIds: roots,
      isCurrent: isCurrent,
      scanAi: scanAiComments,
    );
    if (roots != null && result is Success && isCurrent()) {
      if (requestOffset == null) desktopFilters.received.clear();
      desktopFilters.received.addAll(roots);
    }
    return result;
  }
}
