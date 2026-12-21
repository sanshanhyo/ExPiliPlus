import 'package:ex_piliplus/common/widgets/colored_box_transition.dart';
import 'package:ex_piliplus/common/widgets/flutter/text_field/controller.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show MainListReply, ReplyInfo, SubjectControl, Mode, CursorReply;
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/reply.dart';
import 'package:ex_piliplus/models/common/reply/reply_sort_type.dart';
import 'package:ex_piliplus/pages/common/common_list_controller.dart';
import 'package:ex_piliplus/pages/common/publish/publish_route.dart';
import 'package:ex_piliplus/pages/video/reply_new/view.dart';
import 'package:ex_piliplus/services/followed_uploader_comment_settings.dart';
import 'package:ex_piliplus/services/followed_uploader_filter_debug.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/feed_back.dart';
import 'package:ex_piliplus/utils/reply_scheme_helper.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/reply_utils.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:collection/collection.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:ex_piliplus/models_new/dynamic/dyn_mention/item.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

mixin MainReplyLocateMixin on ReplyLocateMixin<MainListReply> {
  final Map args = Get.arguments ?? const {};

  Int64? targetRootRpId; // highlight
  void clearTargetRootRpId() {
    args.remove(rootRpIdKey);
    targetRootRpId = null;
  }

  @override
  void onInit() {
    if (args[rootRpIdKey] case final int rpid) {
      rootRpId = Int64(rpid);
    }
    super.onInit();
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<MainListReply> response) {
    final flag = super.customHandleResponse(isRefresh, response);
    if (isRefresh && rootRpId != null && args.containsKey(rootRpIdKey)) {
      final replies = response.response.replies;
      final rootReply = replies.firstWhereOrNull((e) => e.id == rootRpId);
      if (rootReply != null) {
        onAnimRootReply(rootReply);
      }
    }
    return flag;
  }

  void onAnimRootReply(ReplyInfo rootReply) {
    targetRootRpId = rootRpId;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => colorAnimController
          .forward(from: 0)
          .whenComplete(clearTargetRootRpId),
    );
  }
}

mixin ReplyLocateMixin<T>
    on ReplyController<T>, GetSingleTickerProviderStateMixin {
  AnimationController? _animController;
  bool get hasAnimController => _animController != null;
  AnimationController get colorAnimController =>
      _animController ??= AnimationController(
        duration: const Duration(milliseconds: 1000),
        vsync: this,
      );

  Animation<Color?>? _colorAnim;
  Animation<Color?> colorAnim(ColorScheme colorScheme) =>
      _colorAnim ??= colorAnimController.drive(
        ColorTween(
          begin: colorScheme.onInverseSurface,
          end: colorScheme.surface,
        ).chain(CurveTween(curve: const Interval(0.8, 1.0))),
      );

  Widget colorAnimWrapper(ColorScheme colorScheme, Widget child) =>
      ColoredBoxTransition(color: colorAnim(colorScheme), child: child);

  @override
  void didChangeDependencies(BuildContext context) {
    super.didChangeDependencies(context);
    _colorAnim = null;
  }

  @override
  void onClose() {
    _colorAnim = null;
    _animController?.dispose();
    _animController = null;
    super.onClose();
  }
}

abstract class ReplyController<R> extends CommonListController<R, ReplyInfo> {
  ReplyController({int count = -1}) : count = RxInt(count);

  int get oid;
  int get replyType;

  /// Every response and queued classifier batch belongs to this subject,
  /// request generation and signed-in account (including same-MID re-login).
  bool Function() captureReplyRequest() {
    final generation = requestGeneration;
    final account = Accounts.mainRevision.value;
    final subject = oid;
    return () =>
        !isClosed &&
        requestGeneration == generation &&
        Accounts.mainRevision.value == account &&
        oid == subject;
  }

  void _onAccountChanged() {
    // Controllers are also created for tabs that have never been shown.
    if (!isClosed && requestGeneration > 0) {
      upMid = null;
      onAccountChanged();
    }
  }

  void onAccountChanged() {
    onReload();
  }

  bool get scanAiComments => false;
  bool get aiRepliesAreNested => false;

  late final followedUploaderDebug = FollowedUploaderFilterDebug(
    enabled: () => Pref.replyFollowedUploaderDebug,
  );

  Iterable<ReplyInfo> get followedUploaderDebugReplies =>
      loadingState.value.dataOrNull ?? const [];

  @override
  Future<void> queryData([bool isRefresh = true]) async {
    final generation = requestGeneration + 1;
    await super.queryData(isRefresh);
    if (isClosed || generation != requestGeneration) return;
    if (loadingState.value is Success) {
      followedUploaderDebug.completeInitialPage(
        () => FollowedUploaderCommentSettings.replyFilter
            .hiddenReplyIds(followedUploaderDebugReplies)
            .map((id) => id.toInt()),
      );
    }
  }

  Int64? rootRpId;
  late final RxInt count;

  late final Rx<ReplySortType> sortType;
  late Mode mode;

  final savedReplies = <Object, List<RichTextItem>?>{};

  Int64? upMid;
  String? nextOffset;

  // Keep the committed cursor and subject untouched during a refresh. A
  // successful first page replaces them; a transport failure leaves the old
  // page usable. onReload still clears state for sort/account/media changes.
  bool _requestingFirstPage = true;
  String? get requestOffset => _requestingFirstPage ? null : nextOffset;
  final networkFailure = Rxn<ReplyNetworkError>();
  bool _failedRefresh = false;

  Future<void> retryComments() {
    if (isClosed || isLoading) return Future.value();
    return _failedRefresh ? onRefresh() : loadNextCommentsPage();
  }

  @override
  Future<void> runPageRequest({
    required bool isRefresh,
    required void Function(LoadingState<R>) publish,
    required void Function(Object) onError,
  }) {
    if (isClosed || (!isRefresh && isLoading)) return Future.value();
    _requestingFirstPage = isRefresh;
    if (isRefresh && !loadingState.value.isSuccess) {
      networkFailure.value = null;
    }
    return super.runPageRequest(
      isRefresh: isRefresh,
      publish: (result) {
        if (result is ReplyNetworkError &&
            loadingState.value.dataOrNull?.isNotEmpty == true) {
          _failedRefresh = isRefresh;
          networkFailure.value = result;
          loadingState.refresh();
          return;
        }
        networkFailure.value = null;
        if (isRefresh && result is Success) {
          page = 1;
          isEnd = false;
          nextOffset = null;
          _loadMorePaused = false;
        }
        publish(result);
      },
      onError: onError,
    );
  }

  SubjectControl? subjectControl;
  late bool hasUpTop = false;
  bool _loadMorePaused = false;
  bool get loadMorePaused => _loadMorePaused;

  @override
  bool get hasFooter => true;

  // comment antifraud
  late final _enableCommAntifraud = Pref.enableCommAntifraud;
  late final _biliSendCommAntifraud = Pref.biliSendCommAntifraud;
  bool get enableCommAntifraud =>
      _enableCommAntifraud || _biliSendCommAntifraud;
  dynamic get sourceId;

  ReplySortType get prefSortType => Pref.replySortType;

  @override
  void onInit() {
    super.onInit();
    Accounts.mainRevision.addListener(_onAccountChanged);
    final cacheSortType = prefSortType;
    sortType = cacheSortType.obs;
    mode = cacheSortType == .time ? Mode.MAIN_LIST_TIME : Mode.MAIN_LIST_HOT;
  }

  @override
  bool get endIfNullOrEmpty => false;

  @override
  void checkIsEnd(int length) {
    final count = this.count.value;
    if (count != -1 && length >= count) {
      isEnd = true;
    }
  }

  bool get _filterIntro => Pref.filterIntro;
  String? intro;
  @pragma('vm:prefer-inline')
  void _removeIntro(MainListReply data) {
    final intro = this.intro;
    if (intro != null &&
        intro.isNotEmpty &&
        _filterIntro &&
        data.replies.isNotEmpty) {
      data.replies.removeWhere((i) => i.content.message.trim() == intro);
    }
  }

  @override
  bool customHandleResponse(bool isRefresh, Success<R> response) {
    final data = response.response as MainListReply;
    count.value = data.subjectControl.count.toInt();
    if (isRefresh) {
      handleSubjectControl(data.subjectControl);
      if (hasUpTop = data.hasUpTop()) {
        data.replies.insert(0, data.upTop);
      }
      if (subjectControl?.title == ReplySortType.select.desc) {
        sortType.value = .select;
      }
    }

    handlePagination(
      cursor: data.cursor,
      offset: data.paginationReply.nextOffset,
    );

    _removeIntro(data);
    // An empty filtered batch can still have a valid server cursor. Pause the
    // footer until the user chooses to continue so it cannot refill endlessly.
    _loadMorePaused = data.replies.isEmpty && !isEnd;

    return false;
  }

  @override
  Future<void> onLoadMore() {
    if (_loadMorePaused || networkFailure.value != null) return Future.value();
    return super.onLoadMore();
  }

  Future<void> loadNextCommentsPage() => queryData(false);

  void handlePagination({required CursorReply cursor, required String offset}) {
    if (cursor.isEnd || offset.isEmpty || nextOffset == offset) isEnd = true;
    nextOffset = offset;
  }

  void handleSubjectControl(SubjectControl control) {
    subjectControl = control;
    upMid = control.upMid;
  }

  @override
  Future<void> onRefresh() {
    if (!loadingState.value.isSuccess) {
      _loadMorePaused = false;
      nextOffset = null;
      subjectControl = null;
      return super.onRefresh();
    }
    return queryData();
  }

  // 排序搜索评论
  void queryBySort() {
    if (isLoading) return;
    switch (sortType.value) {
      case ReplySortType.time:
        sortType.value = ReplySortType.hot;
        mode = Mode.MAIN_LIST_HOT;
        break;
      case ReplySortType.hot:
        sortType.value = ReplySortType.time;
        mode = Mode.MAIN_LIST_TIME;
        break;
      case ReplySortType.select:
        return;
    }
    feedBack();
    onReload();
  }

  (bool inputDisable, String? hint) get replyHint {
    String? hint;
    bool inputDisable = false;
    try {
      if (subjectControl case final subjectControl?) {
        inputDisable = subjectControl.inputDisable;
        if (subjectControl.hasRootText()) {
          final rootText = subjectControl.rootText;
          if (inputDisable) {
            SmartDialog.showToast(rootText);
          }
          if (rootText.contains('可发') || rootText.contains('可见')) {
            hint = rootText;
          }
        }
      }
    } catch (_) {}
    return (inputDisable, hint);
  }

  void onReply(
    ReplyInfo? replyItem, {
    int? oid,
    int? replyType,
    MentionItem? mentionItem,
  }) {
    if (loadingState.value case Error(:final errMsg, :final code)) {
      if (errMsg != null && (code == 12061 || code == 12002)) {
        SmartDialog.showToast(errMsg);
        return;
      }
    }

    assert(replyItem != null || (oid != null && replyType != null));

    final (bool inputDisable, String? hint) = replyHint;
    if (inputDisable) {
      return;
    }

    final key = oid ?? replyItem!.oid + replyItem.id;
    Get.key.currentState!
        .push(
          PublishRoute(
            pageBuilder: (buildContext, animation, secondaryAnimation) {
              return ReplyPage(
                hint: hint,
                oid: oid ?? replyItem!.oid.toInt(),
                root: oid != null ? 0 : replyItem!.id.toInt(),
                parent: oid != null ? 0 : replyItem!.id.toInt(),
                replyType: replyItem?.type.toInt() ?? replyType!,
                replyItem: replyItem,
                mentionItem: mentionItem,
                items: savedReplies[key],

                /// hd api deprecated
                // canUploadPic: canUploadPic,
                onSave: (reply) {
                  if (reply.isEmpty) {
                    savedReplies.remove(key);
                  } else {
                    savedReplies[key] = reply.toList();
                  }
                },
              );
            },
            settings: RouteSettings(arguments: Get.arguments),
          ),
        )
        .then(
          (replyInfo) {
            if (replyInfo is ReplyInfo) {
              savedReplies.remove(key);
              if (loadingState.value case Success(:final response)) {
                if (response == null) {
                  loadingState.value = Success([replyInfo]);
                } else {
                  if (oid != null) {
                    response.insert(hasUpTop ? 1 : 0, replyInfo);
                  } else {
                    replyItem!
                      ..count += 1
                      ..replies.add(replyInfo);
                  }
                  loadingState.refresh();
                }
              } else {
                loadingState.value = Success([replyInfo]);
              }
              count.value += 1;

              // check reply
              if (enableCommAntifraud) {
                onCheckReply(replyInfo, isManual: false);
              }
            }
          },
        );
  }

  void onRemove(int index, ReplyInfo item, int? subIndex) {
    if (subIndex == null) {
      loadingState.value.data!.removeAt(index);
    } else {
      item
        ..count -= 1
        ..replies.removeAt(subIndex);
    }
    count.value -= 1;
    loadingState.refresh();
  }

  void onCheckReply(ReplyInfo replyInfo, {bool isManual = true}) {
    ReplyUtils.onCheckReply(
      replyInfo: replyInfo,
      biliSendCommAntifraud: _biliSendCommAntifraud,
      sourceId: sourceId,
      isManual: isManual,
    );
  }

  Future<void> onToggleTop(
    ReplyInfo item,
    int index,
    oid,
    int type,
  ) async {
    bool isUpTop = item.replyControl.isUpTop;
    final res = await ReplyHttp.replyTop(
      oid: oid,
      type: type,
      rpid: item.id,
      isUpTop: isUpTop,
    );
    if (res.isSuccess) {
      item.replyControl.isUpTop = !isUpTop;
      if (!isUpTop && index != 0) {
        final list = loadingState.value.data!;
        list
          ..first.replyControl.isUpTop = false
          ..insert(0, list.removeAt(index));
      }
      loadingState.refresh();
      SmartDialog.showToast(
        isUpTop
            ? Get.context!.l10n.replyUnpinned
            : Get.context!.l10n.replyPinned,
      );
    } else {
      res.toast();
    }
  }

  @override
  void onClose() {
    Accounts.mainRevision.removeListener(_onAccountChanged);
    followedUploaderDebug.dispose();
    savedReplies.clear();
    super.onClose();
  }
}
