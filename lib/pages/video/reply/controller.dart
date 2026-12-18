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
  int? _desktopQueryOid;
  bool _pendingDesktopRefresh = false;

  @override
  Set<Int64>? get receivedFoldRootIds =>
      openDesktopThread == null ? null : desktopFilters.received;

  /// A filter change must also take effect if pagination was already in flight.
  @override
  Future<void> refreshDesktopComments() async {
    if (isClosed) return;
    if (isLoading) {
      _pendingDesktopRefresh = true;
      return;
    }
    _pendingDesktopRefresh = false;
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

  /// A part change can arrive while a previous comment page is still loading.
  /// Retry from the first page if the response belongs to another video.
  @override
  Future<void> queryData([bool isRefresh = true]) async {
    if (openDesktopThread == null) return super.queryData(isRefresh);
    if (isLoading) return;

    do {
      final currentOid = oid;
      if (_desktopQueryOid != null && _desktopQueryOid != currentOid) {
        desktopFilters.onlyUploader.value = false;
        upMid = null;
        _pendingDesktopRefresh = false;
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
        // The old thread reference must not jump the next video's list.
        if (args.containsKey(secondRpIdKey)) args.remove(secondRpIdKey);
        if (scrollController.hasClients) scrollController.jumpTo(0);
        loadingState.value = LoadingState.loading();
      }
      if (isRefresh) desktopFilters.received.clear();
      _desktopQueryOid = currentOid;
      await super.queryData(isRefresh);
    } while (!isClosed && oid != _desktopQueryOid);
    if (_pendingDesktopRefresh && !isClosed) await refreshDesktopComments();
  }

  @override
  Future<void> onReload() {
    if (openDesktopThread != null && isLoading && _desktopQueryOid != oid) {
      // The active request will trigger a first-page reload for the new video.
      return Future.value();
    }
    return super.onReload();
  }

  @override
  Future<void> loadFoldList({bool toast = true}) async {
    if (openDesktopThread == null) return super.loadFoldList(toast: toast);
    if (isLoading || foldCard == null) return;
    final requestedOid = oid;
    await super.loadFoldList(toast: toast);
    if (!isClosed && (oid != requestedOid || _pendingDesktopRefresh)) {
      await refreshDesktopComments();
    }
  }

  bool get _staleDesktopResponse =>
      _desktopQueryOid != null && (isClosed || _desktopQueryOid != oid);

  @override
  bool customHandleResponse(bool isRefresh, Success<MainListReply> response) =>
      _staleDesktopResponse || super.customHandleResponse(isRefresh, response);

  @override
  bool handleError(String? errMsg) =>
      _staleDesktopResponse || super.handleError(errMsg);

  @override
  Future<LoadingState<MainListReply>> customGetData() async {
    final roots = openDesktopThread == null ? null : <Int64>{};
    final result = await ReplyGrpc.mainList(
      receivedRootIds: roots,
      oid: oid,
      rpid: rootRpId,
      type: replyType,
      mode: mode,
      offset: nextOffset,
      scanAi: scanAiComments,
    );
    if (roots != null && result is Success && !_staleDesktopResponse) {
      desktopFilters.received.addAll(roots);
    }
    return result;
  }
}
