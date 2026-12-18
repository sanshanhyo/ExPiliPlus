import 'package:ex_piliplus/pages/common/reply/desktop_reply_owner.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show MainListReply, ReplyInfo;
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/dynamic/dyn_mention/item.dart';
import 'package:ex_piliplus/pages/common/reply/fold/reply_fold_mixin.dart';
import 'package:ex_piliplus/pages/common/reply/reply_controller.dart';
import 'package:ex_piliplus/pages/common/reply/vote/reply_vote_mixin.dart';
import 'package:ex_piliplus/pages/video/reply/comment_plus_one_reply_mixin.dart';
import 'package:ex_piliplus/pages/video/controller.dart';
import 'package:ex_piliplus/pages/video/reply_reply/view.dart';
import 'package:ex_piliplus/utils/id_utils.dart';
import 'package:ex_piliplus/utils/reply_scheme_helper.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/widgets.dart' show BoxConstraints, WidgetsBinding;
import 'package:get/get.dart';

class VideoReplyController extends ReplyController<MainListReply>
    with
        ReplyVoteMixin,
        GetSingleTickerProviderStateMixin,
        ReplyLocateMixin,
        MainReplyLocateMixin,
        BaseReplyFoldMixin<MainListReply>,
        ReplyFoldMixin,
        CommentPlusOneReplyMixin<MainListReply>,
        DesktopReplyOwner {
  VideoReplyController({
    required this.heroTag,
  });
  late final isPugv = videoCtr.videoType == .pugv;

  @override
  int get oid => isPugv ? videoCtr.epId! : videoCtr.aid;

  @override
  int get replyType => videoCtr.videoType.replyType;

  @override
  bool get scanAiComments => true;

  final String heroTag;
  late final videoCtr = Get.find<VideoDetailController>(tag: heroTag);
  void Function(ReplyInfo replyItem, int? id)? openDesktopThread;
  int? _requestedOid;

  @override
  Set<Int64>? get receivedFoldRootIds =>
      openDesktopThread == null ? null : desktopFilters.received;

  /// A filter change must also take effect if pagination was already in flight.
  @override
  Future<void> refreshDesktopComments() async {
    if (isClosed) return;
    if (scrollController.hasClients) scrollController.jumpTo(0);
    await onReload();
  }

  @override
  MentionItem? get mentionItem {
    if (videoCtr.isUgc) {
      try {
        return videoCtr.ugcIntroCtr.videoDetail.value.owner?.mentionItem;
      } catch (_) {
        if (kDebugMode) rethrow;
      }
    }
    return null;
  }

  @override
  dynamic get sourceId => IdUtils.av2bv(videoCtr.aid);

  @override
  void onAnimRootReply(ReplyInfo rootReply) {
    if (args[secondRpIdKey] case final int secondRpId) {
      clearTargetRootRpId();
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => replyReply(rootReply, secondRpId),
      );
    } else {
      super.onAnimRootReply(rootReply);
    }
  }

  void replyReply(ReplyInfo replyItem, int? id) {
    if (openDesktopThread case final open?) {
      open(replyItem, id);
      return;
    }
    videoCtr.childKey.currentState?.showBottomSheet(
      constraints: const BoxConstraints(),
      (context) => VideoReplyReplyPanel(
        id: id,
        oid: replyItem.oid.toInt(),
        rpid: replyItem.id.toInt(),
        firstFloor: replyItem.replyControl.isNote ? null : replyItem,
        replyType: videoCtr.videoType.replyType,
        isVideoDetail: true,
        isNested: videoCtr.scrollKey.currentContext != null,
        upMid: upMid,
      ),
    );
  }

  /// Do not fetch for an unopened tab. If the old first page is still
  /// loading, its generation must be superseded without waiting for it.
  void reloadForSubjectChange() {
    if (!isClosed && _requestedOid != null && _requestedOid != oid) {
      onReload();
    }
  }

  @override
  Future<void> queryData([bool isRefresh = true]) async {
    if (isClosed) return;
    final currentOid = oid;
    if (_requestedOid != null && _requestedOid != currentOid) {
      desktopFilters.onlyUploader.value = false;
      upMid = null;
      isRefresh = true;
      nextOffset = null;
      subjectControl = null;
      hasUpTop = false;
      voteCard = null;
      foldCard = null;
      isEnd = false;
      page = 1;
      rootRpId = null;
      targetRootRpId = null;
      if (args.containsKey(rootRpIdKey)) args.remove(rootRpIdKey);
      if (args.containsKey(secondRpIdKey)) args.remove(secondRpIdKey);
      if (scrollController.hasClients) scrollController.jumpTo(0);
      loadingState.value = LoadingState.loading();
    }
    if (isRefresh && openDesktopThread != null) desktopFilters.received.clear();
    _requestedOid = currentOid;
    final generation = requestGeneration + 1;
    await super.queryData(isRefresh);
    // Fall back for callers that changed subjects without explicitly notifying
    // this controller. A new request in the meantime already owns the list.
    if (!isClosed && generation == requestGeneration && currentOid != oid) {
      await onReload();
    }
  }

  bool get _staleDesktopResponse =>
      _requestedOid != null && (isClosed || _requestedOid != oid);

  @override
  bool customHandleResponse(bool isRefresh, Success<MainListReply> response) =>
      _staleDesktopResponse || super.customHandleResponse(isRefresh, response);

  @override
  bool handleError(String? errMsg) =>
      _staleDesktopResponse || super.handleError(errMsg);

  @override
  Future<LoadingState<MainListReply>> customGetData() async {
    final isCurrent = captureReplyRequest();
    final roots = openDesktopThread == null ? null : <Int64>{};
    final result = await ReplyGrpc.mainList(
      isCurrent: isCurrent,
      receivedRootIds: roots,
      oid: oid,
      rpid: rootRpId,
      type: replyType,
      mode: mode,
      offset: nextOffset,
      scanAi: scanAiComments,
    );
    if (roots != null && result is Success && isCurrent()) {
      desktopFilters.received.addAll(roots);
    }
    return result;
  }
}
