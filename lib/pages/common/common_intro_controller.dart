import 'dart:async' show FutureOr, Timer;

import 'package:yuri/http/fav.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/user.dart';
import 'package:yuri/http/video.dart';
import 'package:yuri/models/common/video/source_type.dart';
import 'package:yuri/models_new/fav/fav_folder/data.dart';
import 'package:yuri/models_new/video/video_detail/data.dart';
import 'package:yuri/models_new/video/video_detail/episode.dart';
import 'package:yuri/models_new/video/video_detail/stat_detail.dart';
import 'package:yuri/models_new/video/video_tag/data.dart';
import 'package:yuri/pages/video/controller.dart';
import 'package:yuri/pages/video/introduction/ugc/widgets/triple_mixin.dart';
import 'package:yuri/services/desktop_online_poll.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/global_data.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

abstract class CommonIntroController extends GetxController
    with GetSingleTickerProviderStateMixin, TripleMixin, FavMixin {
  static final Set<String> _autoLikedBvids = <String>{};

  late final String heroTag;

  int get aid => videoDetailCtr.aid;
  String get bvid => videoDetailCtr.bvid;
  RxInt get cid => videoDetailCtr.cid;
  late final videoDetailCtr = Get.find<VideoDetailController>(tag: heroTag);

  // 是否稍后再看
  late final RxBool hasLater;

  final Rx<List<VideoTagItem>?> videoTags = Rx<List<VideoTagItem>?>(null);

  bool isProcessing = false;
  Future<void> handleAction(FutureOr Function() action) async {
    if (!isProcessing) {
      isProcessing = true;
      await action();
      isProcessing = false;
    }
  }

  @override
  late final isLogin = Accounts.main.isLogin;

  StatDetail? getStat();

  @override
  void updateFavCount(int count) {
    getStat()?.favorite += count;
  }

  final Rx<VideoDetailData> videoDetail = VideoDetailData().obs;

  void queryVideoIntro();

  bool prevPlay();
  bool nextPlay();

  void actionShareVideo(BuildContext context);

  Future<bool> tryAutoLikeOpenedVideo({
    String? targetBvid,
    StatDetail? stat,
  }) async {
    final effectiveBvid = targetBvid ?? bvid;
    if (!Pref.autoLikeOpenedVideo ||
        !isLogin ||
        hasLike.value ||
        effectiveBvid.isEmpty ||
        _autoLikedBvids.contains(effectiveBvid)) {
      return false;
    }
    _autoLikedBvids.add(effectiveBvid);

    final result = await VideoHttp.likeVideo(bvid: effectiveBvid, type: true);
    if (isClosed || effectiveBvid != bvid) {
      return false;
    }
    if (result.isSuccess) {
      stat?.like++;
      hasLike.value = true;
      return true;
    }
    if (kDebugMode) {
      debugPrint('auto like opened video failed: $result');
    }
    return false;
  }

  void onChangeEpisode(BaseEpisodeItem episode);

  // 同时观看
  final bool isShowOnlineTotal = Pref.enableOnlineTotal;
  late final RxString total = '1'.obs;
  Timer? timer;
  DesktopOnlinePoll? _desktopPoll;
  AppLifecycleListener? _onlineLifecycle;

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments;
    heroTag = args['heroTag'];
    hasLater = RxBool(
      args['viewLater'] ?? args['sourceType'] == SourceType.watchLater,
    );

    queryVideoIntro();
    startTimer();
  }

  void startTimer() {
    if (!isShowOnlineTotal) return;
    if (PlatformUtils.isDesktop) {
      if (_desktopPoll != null) return;
      final poll = _desktopPoll = DesktopOnlinePoll(
        _fetchOnlineTotal,
        onValue: (value) => total.value = value,
      );
      void sync(AppLifecycleState? state) {
        poll.setForeground(state == null || state == AppLifecycleState.resumed);
      }

      _onlineLifecycle = AppLifecycleListener(onStateChange: sync);
      sync(WidgetsBinding.instance.lifecycleState);
      return;
    }
    queryOnlineTotal();
    timer ??= Timer.periodic(const Duration(seconds: 10), (Timer timer) {
      queryOnlineTotal();
    });
  }

  void cancelTimer() {
    _onlineLifecycle?.dispose();
    _onlineLifecycle = null;
    _desktopPoll?.dispose();
    _desktopPoll = null;
    timer?.cancel();
    timer = null;
  }

  // 查看同时在看人数
  Future<void> queryOnlineTotal() async {
    if (!isShowOnlineTotal) return;
    if (PlatformUtils.isDesktop) return _desktopPoll?.refresh();
    final count = await _fetchOnlineTotal();
    if (count != null) total.value = count;
  }

  Future<String?> _fetchOnlineTotal() async {
    final video = bvid;
    final part = cid.value;
    final result = await VideoHttp.onlineTotal(
      aid: aid,
      bvid: video,
      cid: part,
    );
    if (PlatformUtils.isDesktop &&
        (isClosed || video != bvid || part != cid.value)) {
      return null;
    }
    return result.dataOrNull;
  }

  @override
  void onClose() {
    cancelTimer();
    super.onClose();
  }

  @override
  Future<void> onPayCoin(int coin, bool coinWithLike) async {
    final stat = getStat();
    if (stat == null) {
      return;
    }
    final res = await VideoHttp.coinVideo(
      bvid: bvid,
      multiply: coin,
      selectLike: coinWithLike ? 1 : 0,
    );
    if (res.isSuccess) {
      SmartDialog.showToast(Get.context!.l10n.videoCoinSucceeded);
      coinNum.value += coin;
      GlobalData().afterCoin(coin);
      stat.coin += coin;
      if (coinWithLike && !hasLike.value) {
        stat.like++;
        hasLike.value = true;
      }
    } else {
      res.toast();
    }
  }

  Future<void> queryVideoTags() async {
    final result = await UserHttp.videoTags(bvid: bvid, cid: cid.value);
    videoTags.value = result.dataOrNull;
  }

  Future<void> viewLater() async {
    final res = await (hasLater.value
        ? UserHttp.toViewDel(aids: aid)
        : UserHttp.toViewLater(bvid: bvid));
    if (res.isSuccess) hasLater.toggle();
  }
}

mixin FavMixin on TripleMixin {
  Set? favIds;
  int? quickFavId;
  late final enableQuickFav = Pref.enableQuickFav;
  final Rx<FavFolderData> favFolderData = FavFolderData().obs;

  (Object, int) get getFavRidType;

  Future<LoadingState<FavFolderData>> queryVideoInFolder() async {
    favIds = null;
    final (rid, type) = getFavRidType;
    final res = await FavHttp.videoInFolder(
      mid: Accounts.main.mid,
      rid: rid,
      type: type,
    );
    if (res case Success(:final response)) {
      favFolderData.value = response;
      favIds = response.list
          ?.where((item) => item.favState == 1)
          .map((item) => item.id)
          .toSet();
    }
    return res;
  }

  int get favFolderId {
    if (this.quickFavId != null) {
      return this.quickFavId!;
    }
    final quickFavId = Pref.quickFavId;
    final list = favFolderData.value.list!;
    if (quickFavId != null) {
      final folderInfo = list.firstWhereOrNull((e) => e.id == quickFavId);
      if (folderInfo != null) {
        return this.quickFavId = quickFavId;
      } else {
        GStorage.setting.delete(SettingBoxKey.quickFavId);
      }
    }
    return this.quickFavId = list.first.id;
  }

  // 收藏
  void showFavBottomSheet(BuildContext context, {bool isLongPress = false}) {
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast(context.l10n.accountPleaseSignIn);
      return;
    }
    // 快速收藏 &
    // 点按 收藏至默认文件夹
    // 长按选择文件夹
    if (enableQuickFav) {
      if (!isLongPress) {
        actionFavVideo(isQuick: true);
      } else {
        PageUtils.showFavBottomSheet(context: context, ctr: this);
      }
    } else if (!isLongPress) {
      PageUtils.showFavBottomSheet(context: context, ctr: this);
    }
  }

  void updateFavCount(int count);

  Future<void> actionFavVideo({bool isQuick = false}) async {
    final (rid, type) = getFavRidType;
    // 收藏至默认文件夹
    if (isQuick) {
      final l10n = Get.context!.l10n;
      SmartDialog.showLoading(msg: l10n.commonLoading);
      queryVideoInFolder().then((res) async {
        if (res.isSuccess) {
          final hasFav = this.hasFav.value;
          final result = hasFav
              ? await FavHttp.unfavAll(rid: rid, type: type)
              : await FavHttp.favVideo(
                  resources: '$rid:$type',
                  addIds: favFolderId.toString(),
                );
          SmartDialog.dismiss();
          if (result.isSuccess) {
            updateFavCount(hasFav ? -1 : 1);
            this.hasFav.toggle();
            SmartDialog.showToast(
              hasFav
                  ? l10n.videoRemovedFromFavorites
                  : l10n.videoAddedToFavorites,
            );
          } else {
            result.toast();
          }
        } else {
          SmartDialog.dismiss();
        }
      });
      return;
    }

    List<int?> addMediaIdsNew = [];
    List<int?> delMediaIdsNew = [];
    try {
      for (final i in favFolderData.value.list!) {
        bool isFaved = favIds?.contains(i.id) == true;
        if (i.favState == 1) {
          if (!isFaved) {
            addMediaIdsNew.add(i.id);
          }
        } else {
          if (isFaved) {
            delMediaIdsNew.add(i.id);
          }
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint(e.toString());
    }
    final l10n = Get.context!.l10n;
    SmartDialog.showLoading(msg: l10n.commonLoading);
    final result = await FavHttp.favVideo(
      resources: '$rid:$type',
      addIds: addMediaIdsNew.join(','),
      delIds: delMediaIdsNew.join(','),
    );
    SmartDialog.dismiss();
    if (result.isSuccess) {
      Get.back();
      final newVal =
          addMediaIdsNew.isNotEmpty || favIds?.length != delMediaIdsNew.length;
      if (hasFav.value != newVal) {
        updateFavCount(newVal ? 1 : -1);
        hasFav.value = newVal;
      }
      SmartDialog.showToast(
        newVal ? l10n.videoAddedToFavorites : l10n.videoRemovedFromFavorites,
      );
    } else {
      result.toast();
    }
  }
}
