import 'dart:async';
import 'dart:collection';

import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo, DetailListReply, DialogListReply;
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/reply/reply_sort_type.dart';
import 'package:ex_piliplus/models_new/dynamic/dyn_mention/item.dart';
import 'package:ex_piliplus/pages/common/publish/publish_route.dart';
import 'package:ex_piliplus/pages/common/reply/fold/reply_fold_mixin.dart';
import 'package:ex_piliplus/pages/common/reply/reply_controller.dart';
import 'package:ex_piliplus/pages/video/reply/comment_plus_one_reply_mixin.dart';
import 'package:ex_piliplus/pages/video/reply_new/view.dart';
import 'package:ex_piliplus/pages/video/reply_reply/tree.dart';
import 'package:ex_piliplus/utils/id_utils.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';

import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:fixnum/fixnum.dart';
import 'package:protobuf/protobuf.dart' show GeneratedMessage;

import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

class VideoReplyReplyController extends ReplyController<GeneratedMessage>
    with
        GetSingleTickerProviderStateMixin,
        ReplyLocateMixin,
        BaseReplyFoldMixin<GeneratedMessage>,
        CommentPlusOneReplyMixin<GeneratedMessage> {
  VideoReplyReplyController({
    required this.hasRoot,
    required this.id,
    required this.oid,
    required this.rpid,
    required this.dialog,
    required this.replyType,
  });
  final int? dialog;
  int? id;
  // 视频aid 请求时使用的oid
  @override
  int oid;
  // rpid 请求楼中楼回复
  int rpid;
  @override
  int replyType;

  @override
  bool get scanAiComments => replyType == 1 || replyType == 33;

  @override
  bool get aiRepliesAreNested => true;

  bool hasRoot = false;
  final firstFloor = Rxn<ReplyInfo>();
  ReplyInfo? _followedUploaderDebugRoot;

  @override
  Iterable<ReplyInfo> get followedUploaderDebugReplies => [
    ?_followedUploaderDebugRoot,
    ...super.followedUploaderDebugReplies,
  ];
  final aiRootHidden = false.obs;

  final index = RxnInt();

  final listController = ListController();

  late final horizontalPreview = Pref.horizontalPreview;

  @override
  dynamic get sourceId => replyType == 1 ? IdUtils.av2bv(oid) : oid;

  @override
  ReplySortType get prefSortType => Pref.reply2SortType;

  late final removedReply = HashMap<Int64, ReplyInfo>();

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  List<ReplyInfo>? getDataList(GeneratedMessage response) {
    if (response is DialogListReply) return response.replies;
    if (response is DetailListReply) return response.root.replies;
    return null;
  }

  @override
  bool customHandleResponse(
    bool isRefresh,
    Success<GeneratedMessage> response,
  ) {
    if (isRefresh) foldCard = null;
    final data = response.response;

    final pagination = switch (data) {
      DialogListReply() => (
        data.subjectControl,
        data.cursor,
        data.paginationReply,
      ),
      DetailListReply() => (
        data.subjectControl,
        data.cursor,
        data.paginationReply,
      ),
      _ => null,
    };
    if (pagination == null) return false;
    if (isRefresh) {
      handleSubjectControl(pagination.$1);
    }

    // reply2Reply // isDialogue.not
    if (data is DetailListReply) {
      _followedUploaderDebugRoot = data.root;
      count.value = data.root.count.toInt();
      if (isRefresh && !hasRoot) {
        firstFloor.value ??= data.root;
      }
      if (id != null) {
        setIndexById(Int64(id!), data.root.replies);
        id = null;
      }

      getFoldCard(data.mixedCards);
    }

    handlePagination(
      cursor: pagination.$2,
      offset: pagination.$3.nextOffset,
    );

    return false;
  }

  Iterable<ReplyInfo> getParentChain(int index, ReplyInfo? firstFloor) {
    final data = loadingState.value.data!;
    final item = data[index];
    final replies = [item];
    for (var i = index - 1, parent = item.parent; i >= 0; i--) {
      final item = data[i];
      if (item.id == parent) {
        replies.add(item);
        parent = item.parent;
      }
    }
    if (firstFloor != null && firstFloor.id != replies.last.id) {
      replies.add(firstFloor);
    }
    return replies.reversed;
  }

  bool setIndexById(Int64 id64, [List<ReplyInfo>? replies]) {
    final index = (replies ?? loadingState.value.data!).indexWhere(
      (item) => item.id == id64,
    );
    if (index != -1) {
      this.index.value = index;
      jumpToItem(index);
      return true;
    }
    return false;
  }

  ExtendedNestedScrollController? nestedController;

  @pragma('vm:notify-debugger-on-exception')
  void jumpToItem(int index) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      colorAnimController.forward(from: 0);
      try {
        // ignore: invalid_use_of_visible_for_testing_member
        final offset = listController.getOffsetToReveal(index, 0.25);
        if (offset.isFinite) {
          if (nestedController case final nestedController?) {
            nestedController.nestedPositions.last.localJumpTo(offset);
          } else {
            scrollController.jumpTo(offset);
          }
        }
      } catch (_) {}
    });
  }

  @override
  Future<LoadingState<GeneratedMessage>> customGetData() async {
    final isCurrent = captureReplyRequest();
    return dialog != null
        ? await ReplyGrpc.dialogList(
            isCurrent: isCurrent,
            type: replyType,
            oid: oid,
            root: rpid,
            dialog: dialog!,
            offset: requestOffset,
            scanAi: scanAiComments,
          )
        : await ReplyGrpc.detailList(
            isCurrent: isCurrent,
            type: replyType,
            oid: oid,
            root: rpid,
            rpid: id ?? 0,
            mode: mode,
            offset: requestOffset,
            scanAi: scanAiComments,
            removed: removedReply,
            onAiRootHidden: (hidden) {
              if (isCurrent()) {
                aiRootHidden.value = hidden;
              }
            },
          );
  }

  @override
  void onAccountChanged() {
    _treeEpoch++;
    _cancelReplyTimer();
    _inflightReply = null;
    replyTree.value = null;
    showReplyTree = false;
    removedReply.clear();
    _followedUploaderDebugRoot = null;
    firstFloor.value = null;
    aiRootHidden.value = false;
    super.onAccountChanged();
  }

  @override
  Future<void> onReload() {
    if (loadingState.value.isSuccess) {
      index.value = null;
    }
    return super.onReload();
  }

  Future<ReplyInfo?> _sendReply(ReplyInfo replyItem) async {
    final (bool inputDisable, String? hint) = replyHint;
    if (inputDisable) return null;

    final oid = replyItem.oid.toInt();
    final root = replyItem.id.toInt();
    final key = oid + root;

    final replyInfo = await Get.key.currentState!.push(
      PublishRoute<ReplyInfo>(
        pageBuilder: (context, _, _) {
          return ReplyPage(
            hint: hint,
            oid: oid,
            root: root,
            parent: root,
            replyType: replyType,
            replyItem: replyItem,
            items: savedReplies[key],
            onSave: (reply) {
              if (reply.isEmpty) {
                savedReplies.remove(key);
              } else {
                savedReplies[key] = reply.toList();
              }
            },
          );
        },
      ),
    );

    if (replyInfo != null) {
      savedReplies.remove(key);
      count.value += 1;
      if (enableCommAntifraud) {
        onCheckReply(replyInfo, isManual: false);
      }
    }
    return replyInfo;
  }

  @override
  Future<void> onReply(
    covariant ReplyInfo replyItem, {
    int? oid,
    int? replyType,
    covariant int index = -1,
    MentionItem? mentionItem,
  }) async {
    assert(index != -1 || replyItem.root == replyItem.id);

    if (await _sendReply(replyItem) case final replyInfo?) {
      loadingState
        ..value.dataOrNull?.insert(index + 1, replyInfo)
        ..refresh();
    }
  }

  void addDesktopReply(ReplyInfo? reply, {ReplyInfo? target}) {
    if (reply == null) {
      onReload();
      return;
    }
    final replies = loadingState.value.dataOrNull;
    if (replies?.any((item) => item.id == reply.id) == true) return;
    if (replies == null) {
      loadingState.value = Success([reply]);
    } else {
      final parentIndex = target == null
          ? -1
          : replies.indexWhere((item) => item.id == target.id);
      replies.insert(parentIndex + 1, reply);
      loadingState.refresh();
      if (replyTree.rawValue != null) {
        final showTree = showReplyTree;
        buildTree();
        showReplyTree = showTree;
      }
    }
    if (count.value >= 0) count.value++;
    if (enableCommAntifraud) onCheckReply(reply, isManual: false);
  }

  int _treeEpoch = 0;
  Timer? _replyTimer;
  Future<void>? _inflightReply;
  final progress = RxDouble(0);

  bool get inFetchReply => _replyTimer != null || _inflightReply != null;

  void _cancelReplyTimer() {
    _replyTimer?.cancel();
    _replyTimer = null;
  }

  void nextReplyRound() {
    _replyTimer = null;
    _inflightReply = _fetchNextReply();
  }

  void _createReplyTimer() {
    _replyTimer = Timer(const Duration(milliseconds: 300), nextReplyRound);
  }

  Future<void> _fetchNextReply() async {
    final epoch = _treeEpoch;
    try {
      if (isEnd && foldCard != null) {
        await loadFoldList(toast: false);
      } else {
        await queryData(false);
      }
    } finally {
      if (epoch == _treeEpoch) _inflightReply = null;
    }
    if (!isClosed && epoch == _treeEpoch && networkFailure.value == null) {
      if (isEnd && foldCard == null) {
        buildTree();
      } else {
        _createReplyTimer();
      }
    }
  }

  @override
  Future<void> queryData([bool isRefresh = true]) async {
    await super.queryData(isRefresh);
    if (isEnd) {
      progress.value = 1;
    } else if (count.rawValue > 0) {
      progress.value =
          (loadingState.rawValue.dataOrNull?.length ?? 0) / count.rawValue;
    }
  }

  @override
  Future<void> onLoadMore() {
    if (_replyTimer != null) {
      assert(_inflightReply == null);
      _cancelReplyTimer();
      return _inflightReply = _fetchNextReply();
    } else if (_inflightReply case final future?) {
      return future;
    }
    return super.onLoadMore();
  }

  @override
  void queryBySort() {
    if (replyTree.rawValue != null) return;
    super.queryBySort();
  }

  @override
  Future<void> onRefresh() async {
    if (replyTree.rawValue != null) return Future.syncValue(null);
    if (_inflightReply != null) await _inflightReply;
    _cancelReplyTimer();
    return super.onRefresh();
  }

  @override
  void onClose() {
    _cancelReplyTimer();
    super.onClose();
  }

  bool showReplyTree = false;
  final replyTree = Rxn<ReplyTree>();

  void buildTree() {
    final data = loadingState.rawValue.data!;
    if (data.isEmpty) return;
    final seen = HashSet<Int64>();
    data.retainWhere((i) => seen.add(i.id));
    showReplyTree = Pref.showReplyThreadButton;
    replyTree.value = ReplyTree.build(
      data: data,
      seen: seen,
      rootId: firstFloor.rawValue?.id ?? data.first.root,
      removed: removedReply,
      foldDepth: Pref.foldDepth,
    );
  }

  void toggleCollapseTree(int index) {
    replyTree
      ..rawValue!.toggleCollapse(index)
      ..refresh();
  }

  bool setIndexByTreeNode(int end, ReplyTreeNode? node) {
    if (node != null) {
      final index = replyTree.rawValue!.reverseIdentityIndexOf(node, end);
      if (index != -1) {
        this.index.value = index;
        jumpToItem(index);
        return true;
      }
    }
    return false;
  }

  Future<void> onReplyByTreeNode(int index, ReplyInfo replyItem) async {
    if (await _sendReply(replyItem) case final replyInfo?) {
      replyTree
        ..rawValue!.appendLeaf(replyInfo, index)
        ..refresh();

      final data = loadingState.rawValue.dataOrNull;
      if (data != null) {
        final index = data.reverseIdentityIndexOf(replyItem);
        data.insert(index + 1, replyInfo);
      }
    }
  }

  void onRemoveByTreeNode(int index, ReplyInfo replyItem) {
    replyTree
      ..rawValue!.remove(index)
      ..refresh();

    final data = loadingState.rawValue.dataOrNull;
    if (data != null) {
      final index = data.reverseIdentityIndexOf(replyItem);
      onRemove(index, replyItem, null);
    }
  }
}
