import 'package:yuri/common/widgets/glass_routes.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:math';

import 'package:yuri/common/widgets/button/icon_button.dart';
import 'package:yuri/common/widgets/scroll_physics.dart';
import 'package:yuri/http/api.dart';
import 'package:yuri/http/constants.dart';
import 'package:yuri/http/init.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/member.dart';
import 'package:yuri/http/search.dart';
import 'package:yuri/http/user.dart';
import 'package:yuri/http/video.dart';
import 'package:yuri/models/common/video/source_type.dart';
import 'package:yuri/models_new/member_card_info/data.dart';
import 'package:yuri/models_new/relation/data.dart';
import 'package:yuri/models_new/video/video_ai_conclusion/model_result.dart';
import 'package:yuri/models_new/video/video_detail/data.dart';
import 'package:yuri/models_new/video/video_detail/dimension.dart';
import 'package:yuri/models_new/video/video_detail/episode.dart';
import 'package:yuri/models_new/video/video_detail/page.dart';
import 'package:yuri/models_new/video/video_detail/staff.dart';
import 'package:yuri/models_new/video/video_detail/stat_detail.dart';
import 'package:yuri/pages/common/common_intro_controller.dart';
import 'package:yuri/pages/dynamics_repost/view.dart';
import 'package:yuri/pages/share_ticket/view.dart';
import 'package:yuri/pages/video/related/controller.dart';
import 'package:yuri/pages/video/reply/controller.dart';
import 'package:yuri/plugin/pl_player/models/play_repeat.dart';
import 'package:yuri/services/service_locator.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/device_utils.dart';
import 'package:yuri/utils/extension/size_ext.dart';
import 'package:yuri/utils/extension/string_ext.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/feed_back.dart';
import 'package:yuri/utils/global_data.dart';
import 'package:yuri/utils/id_utils.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/request_utils.dart';
import 'package:yuri/utils/share_utils.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:yuri/utils/utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:yuri/common/widgets/scroll_physics.dart'
    show ReloadMixin;
import 'package:yuri/utils/android/android_helper.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class UgcIntroController extends CommonIntroController with ReloadMixin {
  late final RxBool expand;
  final RxBool status = true.obs;

  // up主粉丝数
  final Rx<MemberCardInfoData> userStat = MemberCardInfoData().obs;
  // 关注状态 默认未关注
  late final Rx<RelationData> followStatus = Rx(RelationData());
  late final RxMap staffRelations = {}.obs;

  // 是否点踩
  final RxBool hasDislike = false.obs;

  late final showArgueMsg = Pref.showArgueMsg;
  late final enableAi = Pref.enableAi;
  late final horizontalMemberPage = Pref.horizontalMemberPage;

  AiConclusionResult? aiConclusionResult;

  late final Map<int?, bool> seasonFavState = {};

  int? _seasonCid;
  int? get seasonCid => _seasonCid;
  late int _sectionIndex = 0;
  int get sectionIndex => _sectionIndex;
  late int _seasonIndex = 0;
  int get seasonIndex => _seasonIndex;
  late int _partIndex = 0;
  int get partIndex => _partIndex;
  final indexNotifier = ValueNotifier(null);

  @override
  void onInit() {
    super.onInit();
    final alwaysExpandIntroPanel = Pref.alwaysExpandIntroPanel;
    expand = RxBool(alwaysExpandIntroPanel);
    if (!alwaysExpandIntroPanel && Pref.expandIntroPanelH) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!expand.value && !DeviceUtils.size.isPortrait) {
          expand.toggle();
        }
      });
    }
    videoDetail.value.title = Get.arguments['title'] ?? '';
  }

  // Reuse the active public intro for playback metadata without another request.
  ({String bvid, Future<LoadingState<VideoDetailData>> request})? pendingPublicIntro;

  // 获取视频简介&分p
  @override
  Future<void> queryVideoIntro() async {
    queryVideoTags();
    final pending = (bvid: bvid, request: VideoHttp.videoIntro(bvid: bvid));
    pendingPublicIntro = pending;
    final LoadingState<VideoDetailData> res;
    try {
      res = await pending.request;
    } finally {
      if (pendingPublicIntro == pending) pendingPublicIntro = null;
    }
    if (res case Success(:final response)) {
      if (response.redirectUrl != null &&
          videoDetailCtr.epId == null &&
          videoDetailCtr.seasonId == null) {
        if (!isClosed) {
          PageUtils.viewPgcFromUri(response.redirectUrl!, off: true);
        }
        return;
      }
      videoPlayerServiceHandler?.onVideoDetailChange(
        response,
        cid.value,
        heroTag,
      );
      final currentDetail = videoDetail.value;
      if (currentDetail.ugcSeason?.id == response.ugcSeason?.id) {
        // keep reversed season
        response.ugcSeason = currentDetail.ugcSeason;
      }
      if (currentDetail.cid == response.cid) {
        // keep reversed pages
        response
          ..pages = currentDetail.pages
          ..isPageReversed = currentDetail.isPageReversed;
      }
      videoDetail.value = response;
      updateIndex(data: response);
      try {
        if (videoDetailCtr.cover.value.isEmpty ||
            (videoDetailCtr.videoUrl.isNullOrEmpty &&
                !videoDetailCtr.isQuerying)) {
          videoDetailCtr.cover.value = response.pic ?? '';
        }
        if (videoDetailCtr.showReply) {
          try {
            Get.find<VideoReplyController>(tag: heroTag)
              ..count.value = response.stat?.reply ?? 0
              ..intro = response.desc?.trim();
          } catch (_) {}
        }
      } catch (_) {}
      queryUserStat(response.staff);
    } else {
      res.toast();
      status.value = false;
    }

    if (isLogin) {
      queryAllStatus();
      queryFollowStatus();
    }
  }

  void updateIndex({
    VideoDetailData? data,
    bool force = false,
  }) {
    data ??= videoDetail.rawValue;

    final pages = data.pages;
    if (pages != null && pages.length > 1) {
      final cid = this.cid.rawValue;
      _partIndex = math.max(0, pages.indexWhere((e) => e.cid == cid));
    } else {
      _partIndex = 0;
    }

    final seasonCid = data.isPageReversed ? data.pages!.last.cid : data.cid;
    if (force || _seasonCid != seasonCid) {
      _seasonCid = seasonCid;
      final season = data.ugcSeason;
      if (season == null) {
        _seasonIndex = 0;
      } else {
        for (final (sectionIndex, section) in season.sections!.indexed) {
          final episodes = section.episodes!;
          for (final (seasonIndex, episode) in episodes.indexed) {
            if (episode.cid == seasonCid) {
              _sectionIndex = sectionIndex;
              _seasonIndex = seasonIndex;
              break;
            }
          }
        }
      }
    }

    // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
    indexNotifier.notifyListeners();
  }

  // 获取up主粉丝数
  Future<void> queryUserStat(List<Staff>? staff) async {
    if (staff != null && staff.isNotEmpty) {
      final res = await Request().get(
        Api.relations,
        queryParameters: {'fids': staff.map((item) => item.mid).join(',')},
      );
      if (res.data['code'] == 0) {
        staffRelations.addAll({'status': true, ...?res.data['data']});
      }
    } else {
      final mid = videoDetail.value.owner?.mid;
      if (mid == null) {
        return;
      }
      final res = await MemberHttp.memberCardInfo(mid: mid);
      if (res case Success(:final response)) {
        userStat.value = response;
      }
    }
  }

  Future<void> queryAllStatus() async {
    final targetBvid = bvid;
    final result = await VideoHttp.videoRelation(bvid: targetBvid);
    if (isClosed || targetBvid != bvid) {
      return;
    }
    if (result case Success(:final response)) {
      late final stat = videoDetail.value.stat;
      if (response.like!) {
        stat?.like = max(1, stat.like);
      }
      if (response.favorite!) {
        stat?.favorite = max(1, stat.favorite);
      }
      hasLike.value = response.like!;
      hasDislike.value = response.dislike!;
      coinNum.value = response.coin!;
      hasFav.value = response.favorite!;
      if (await tryAutoLikeOpenedVideo(targetBvid: targetBvid, stat: stat)) {
        hasDislike.value = false;
      }
    }
  }

  // 一键三连
  @override
  Future<void> actionTriple() async {
    final l10n = Get.context!.l10n;
    feedBack();
    if (!isLogin) {
      SmartDialog.showToast(l10n.accountPleaseSignIn);
      return;
    }
    if (hasLike.value && hasCoin && hasFav.value) {
      // 已点赞、投币、收藏
      SmartDialog.showToast(l10n.videoGreatCoined);
      return;
    }
    final result = await VideoHttp.ugcTriple(bvid: bvid);
    if (result case Success(:final response)) {
      late final stat = videoDetail.value.stat;
      if (response.like == true && !hasLike.value) {
        stat?.like++;
        hasLike.value = true;
      }
      if (response.coin == true && !hasCoin) {
        stat?.coin += 2;
        coinNum.value = 2;
        GlobalData().afterCoin(2);
      }
      if (response.fav == true && !hasFav.value) {
        stat?.favorite++;
        hasFav.value = true;
      }
      hasDislike.value = false;
      if (!hasCoin) {
        SmartDialog.showToast(l10n.videoCoinFailed);
      } else {
        SmartDialog.showToast(l10n.videoGreatCoinedSucceeded);
      }
    } else {
      result.toast();
    }
  }

  // （取消）点赞
  @override
  Future<void> actionLikeVideo() async {
    final l10n = Get.context!.l10n;
    if (!isLogin) {
      SmartDialog.showToast(l10n.accountPleaseSignIn);
      return;
    }
    if (videoDetail.value.stat == null) {
      return;
    }
    final newVal = !hasLike.value;
    final result = await VideoHttp.likeVideo(bvid: bvid, type: newVal);
    if (result case Success(:final response)) {
      SmartDialog.showToast(newVal ? response : l10n.videoUnlikeSucceeded);
      videoDetail.value.stat?.like += newVal ? 1 : -1;
      hasLike.value = newVal;
      if (newVal) {
        hasDislike.value = false;
      }
    } else {
      result.toast();
    }
  }

  Future<void> actionDislikeVideo() async {
    final l10n = Get.context!.l10n;
    if (!isLogin) {
      SmartDialog.showToast(l10n.accountPleaseSignIn);
      return;
    }
    final res = await VideoHttp.dislikeVideo(
      bvid: bvid,
      type: !hasDislike.value,
    );
    if (res.isSuccess) {
      if (!hasDislike.value) {
        SmartDialog.showToast(l10n.videoDislikeSucceeded);
        hasDislike.value = true;
        if (hasLike.value) {
          videoDetail.value.stat?.like--;
          hasLike.value = false;
        }
      } else {
        SmartDialog.showToast(l10n.videoRemoveDislikeSucceeded);
        hasDislike.value = false;
      }
    } else {
      res.toast();
    }
  }

  @override
  int get copyright => videoDetail.value.copyright ?? 1;

  @override
  (Object, int) get getFavRidType => (aid, 2);

  @override
  StatDetail? getStat() => videoDetail.value.stat;

  // 分享视频
  @override
  void actionShareVideo(BuildContext context) {
    final l10n = context.l10n;
    final videoDetail = this.videoDetail.value;
    final cid = this.cid.value;
    final partIndex = videoDetail.pages?.indexWhere((e) => e.cid == cid);
    final addIndex = partIndex != null && partIndex > 0;
    final playedTimePos = videoDetailCtr.playedTimePos(addIndex);
    final videoUrl =
        '${HttpString.baseUrl}/video/$bvid/${addIndex ? '?p=${partIndex + 1}' : ''}';
    showGlassDialog(
      context: context,
      builder: (_) => SimpleDialog(
        clipBehavior: Clip.hardEdge,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          ListTile(
            dense: true,
            title: Text(
              l10n.commonCopyLink,
              style: const TextStyle(fontSize: 14),
            ),
            onTap: () {
              Get.back();
              Utils.copyText(videoUrl);
            },
            trailing: playedTimePos.isNotEmpty
                ? iconButton(
                    tooltip: l10n.videoShareAtCurrentTime,
                    icon: const Icon(Icons.timer_outlined),
                    onPressed: () {
                      Get.back();
                      Utils.copyText('$videoUrl$playedTimePos');
                    },
                  )
                : null,
          ),
          ListTile(
            dense: true,
            title: Text(
              l10n.commonOpenInAnotherApp,
              style: const TextStyle(fontSize: 14),
            ),
            onTap: () {
              Get.back();
              PiliAndroidHelper.openUrl(videoUrl);
            },
          ),
          ListTile(
            dense: true,
            title: Text(
              l10n.videoShareAsTicket,
              style: const TextStyle(fontSize: 14),
            ),
            onTap: () {
              Get.back();
              ShareTicketPage.push(context, videoDetail);
            },
          ),
          if (PlatformUtils.isMobile)
            ListTile(
              dense: true,
              title: Text(
                l10n.videoShareVideo,
                style: const TextStyle(fontSize: 14),
              ),
              onTap: () {
                Get.back();
                ShareUtils.shareText(
                  l10n.videoShareText(
                    videoDetail.title!,
                    videoDetail.owner!.name!,
                    videoUrl,
                  ),
                );
              },
            ),
          if (isLogin)
            ListTile(
              dense: true,
              title: Text(
                l10n.videoShareToFeed,
                style: const TextStyle(fontSize: 14),
              ),
              onTap: () {
                Get.back();
                showGlassSheet(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  enableDrag: !PlatformUtils.isMobile,
                  isDismissible: !PlatformUtils.isMobile,
                  builder: (context) => RepostPanel(
                    rid: videoDetail.aid,
                    dynType: 8,
                    pic: videoDetail.pic,
                    title: videoDetail.title,
                    uname: videoDetail.owner?.name,
                    replyInfo: (
                      oid: videoDetailCtr.aid,
                      replyType: videoDetailCtr.videoType.replyType,
                    ),
                    mentionItem: videoDetail.owner?.mentionItem,
                  ),
                );
              },
            ),
          if (isLogin)
            ListTile(
              dense: true,
              title: Text(
                l10n.videoShareToMessages,
                style: const TextStyle(fontSize: 14),
              ),
              onTap: () {
                Get.back();
                try {
                  PageUtils.pmShare(
                    context,
                    content: {
                      "id": videoDetail.aid!.toString(),
                      "title": videoDetail.title!,
                      "headline": videoDetail.title!,
                      "source": 5,
                      "thumb": videoDetail.pic!,
                      "author": videoDetail.owner!.name!,
                      "author_id": videoDetail.owner!.mid!.toString(),
                    },
                  );
                } catch (e) {
                  SmartDialog.showToast(e.toString());
                }
              },
            ),
        ],
      ),
    );
  }

  // 查询关注状态
  Future<void> queryFollowStatus() async {
    final videoDetail = this.videoDetail.value;
    if (videoDetail.owner == null || videoDetail.staff?.isNotEmpty == true) {
      return;
    }
    final res = await UserHttp.userRelation(videoDetail.owner!.mid!);
    if (res case Success(:final response)) {
      if (response.special == 1) response.attribute = -10;
      followStatus.value = response;
    }
  }

  // 关注/取关up
  Future<void> actionRelationMod(BuildContext context) async {
    if (!isLogin) {
      SmartDialog.showToast(context.l10n.accountPleaseSignIn);
      return;
    }
    final videoDetail = this.videoDetail.value;
    if (videoDetail.staff?.isNotEmpty == true) {
      return;
    }
    int? mid = videoDetail.owner?.mid;
    if (mid == null) {
      return;
    }
    int attr = followStatus.value.attribute ?? 0;
    if (attr == 128) {
      final res = await VideoHttp.relationMod(
        mid: mid,
        act: 6,
        reSrc: 11,
      );
      if (res.isSuccess) {
        followStatus
          ..value.attribute = 0
          ..refresh();
      }
      return;
    } else {
      RequestUtils.actionRelationMod(
        context: context,
        mid: mid,
        isFollow: attr != 0,
        followStatus: followStatus.value,
        afterMod: (attribute) {
          followStatus
            ..value.attribute = attribute
            ..refresh();
          Timer(const Duration(milliseconds: 500), queryFollowStatus);
        },
      );
    }
  }

  // 修改分P或番剧分集
  @override
  Future<bool> onChangeEpisode(
    BaseEpisodeItem episode, {
    bool isStein = false,
  }) async {
    final selection = videoDetailCtr.beginEpisodeSelection();
    try {
      final String bvid = episode.bvid ?? this.bvid;
      final int aid = episode.aid ?? IdUtils.bv2av(bvid);
      int? cid = episode.cid;
      Dimension? dimension;
      if (cid == null) {
        if (await SearchHttp.ab2cWithDimension(aid: aid, bvid: bvid)
            case final res?) {
          cid = res.cid;
          dimension = res.dimension;
        }
      }
      if (cid == null ||
          isClosed ||
          !videoDetailCtr.isCurrentEpisodeSelection(selection)) {
        return false;
      }

      final String? cover = episode.cover;

      // 重新获取视频资源
      if (videoDetailCtr.isPlayAll) {
        if (videoDetailCtr.mediaList.indexWhere((item) => item.bvid == bvid) ==
            -1) {
          if (dimension == null && episode is EpisodeItem) {
            dimension = episode.page?.dimension;
          }
          PageUtils.toVideoPage(
            bvid: bvid,
            cid: cid,
            cover: cover,
            dimension: dimension,
          );
          return false;
        }
      }

      final lastBvid = videoDetailCtr.bvid;

      videoDetailCtr
        ..plPlayerController.pause()
        ..makeHeartBeat()
        ..updateMediaListHistory(aid)
        ..onReset(isStein: isStein)
        ..bvid = bvid
        ..aid = aid
        ..cid.value = cid;
      final sourceLoad = videoDetailCtr.queryVideoUrl();

      if (lastBvid != bvid) {
        reload = true;
        aiConclusionResult = null;

        if (cover != null && cover.isNotEmpty) {
          videoDetailCtr.cover.value = cover;
        }

        // 重新请求相关视频
        if (videoDetailCtr.plPlayerController.showRelatedVideo) {
          try {
            Get.find<RelatedController>(tag: heroTag)
              ..bvid = bvid
              ..queryData();
          } catch (_) {}
        }

        // 重新请求评论
        if (videoDetailCtr.showReply) {
          try {
            Get.find<VideoReplyController>(tag: heroTag)
                .reloadForSubjectChange();
          } catch (_) {}
        }

        hasLater.value = videoDetailCtr.sourceType == SourceType.watchLater;
        queryVideoIntro();
      } else {
        updateIndex();
        if (episode is Part) {
          final videoDetail = this.videoDetail.value;
          videoPlayerServiceHandler?.onVideoDetailChange(
            episode,
            cid,
            heroTag,
            artist: videoDetail.owner?.name,
            cover: videoDetail.pic,
          );
        }
      }

      queryOnlineTotal();
      await sourceLoad;
      return videoDetailCtr.isCurrentEpisodeSelection(selection);
    } catch (e) {
      if (kDebugMode) debugPrint('ugc onChangeEpisode: $e');
      return false;
    }
  }

  /// 播放上一个
  @override
  bool prevPlay({bool skipPart = false}) {
    final List<BaseEpisodeItem> episodes = <BaseEpisodeItem>[];
    bool isPart = false;
    final videoDetail = this.videoDetail.value;
    if (!skipPart && videoDetail.hasParts) {
      isPart = true;
      episodes.addAll(videoDetail.pages!);
    } else if (videoDetailCtr.isPlayAll) {
      episodes.addAll(videoDetailCtr.mediaList);
    } else if (videoDetail.hasSeason) {
      for (final section in videoDetail.ugcSeason!.sections!) {
        episodes.addAll(section.episodes!);
      }
    }

    final targetCid = skipPart ? seasonCid : this.cid.rawValue;
    final currIndex = episodes.indexWhere((e) => e.cid == targetCid);

    int prevIndex = currIndex - 1;
    final playRepeat = videoDetailCtr.plPlayerController.playRepeat;

    // 列表循环
    if (prevIndex < 0) {
      if (isPart && (videoDetailCtr.isPlayAll || videoDetail.hasSeason)) {
        return prevPlay(skipPart: true);
      }
      if (playRepeat == PlayRepeat.listCycle) {
        prevIndex = episodes.length - 1;
      } else {
        return false;
      }
    }

    int? cid = episodes[prevIndex].cid;
    while (cid == null) {
      prevIndex--;
      if (prevIndex < 0) {
        return false;
      }
      cid = episodes[prevIndex].cid;
    }

    if (cid != this.cid.value) {
      onChangeEpisode(episodes[prevIndex]);
      return true;
    } else {
      return false;
    }
  }

  /// 列表循环或者顺序播放时，自动播放下一个
  @override
  bool nextPlay({bool skipPart = false}) {
    try {
      final List<BaseEpisodeItem> episodes = <BaseEpisodeItem>[];
      bool isPart = false;
      final videoDetail = this.videoDetail.value;

      // part -> playall -> season
      if (!skipPart && videoDetail.hasParts) {
        isPart = true;
        final List<Part> pages = videoDetail.pages!;
        episodes.addAll(pages);
      } else if (videoDetailCtr.isPlayAll) {
        episodes.addAll(videoDetailCtr.mediaList);
      } else if (videoDetail.ugcSeason != null) {
        for (final section in videoDetail.ugcSeason!.sections!) {
          episodes.addAll(section.episodes!);
        }
      }

      final PlayRepeat playRepeat =
          videoDetailCtr.plPlayerController.playRepeat;

      if (episodes.isEmpty) {
        if (playRepeat == PlayRepeat.listCycle) {
          videoDetailCtr.plPlayerController.play(repeat: true);
          return true;
        }
        if (playRepeat == PlayRepeat.autoPlayRelated &&
            videoDetailCtr.plPlayerController.showRelatedVideo) {
          return playRelated();
        }
        return false;
      }

      final targetCid = skipPart ? seasonCid : this.cid.rawValue;
      final currIndex = episodes.indexWhere((e) => e.cid == targetCid);

      int nextIndex = currIndex + 1;

      if (!isPart &&
          videoDetailCtr.isPlayAll &&
          currIndex == episodes.length - 2) {
        videoDetailCtr.getMediaList();
      }

      // 列表循环
      if (nextIndex >= episodes.length) {
        if (isPart &&
            (videoDetailCtr.isPlayAll || videoDetail.ugcSeason != null)) {
          return nextPlay(skipPart: true);
        }

        if (playRepeat == PlayRepeat.listCycle) {
          nextIndex = 0;
        } else if (playRepeat == PlayRepeat.autoPlayRelated &&
            videoDetailCtr.plPlayerController.showRelatedVideo) {
          return playRelated();
        } else {
          return false;
        }
      }

      int? cid = episodes[nextIndex].cid;
      while (cid == null) {
        nextIndex++;
        if (nextIndex >= episodes.length) {
          return false;
        }
        cid = episodes[nextIndex].cid;
      }

      if (cid != this.cid.value) {
        onChangeEpisode(episodes[nextIndex]);
        return true;
      } else {
        return false;
      }
    } catch (_) {
      return false;
    }
  }

  bool playRelated() {
    if (isClosed) return false;
    RelatedController relatedCtr;
    if (Get.isRegistered<RelatedController>(tag: heroTag)) {
      relatedCtr = Get.find<RelatedController>(tag: heroTag);
    } else {
      final requestedBvid = bvid;
      relatedCtr = Get.put(
        RelatedController(
          autoQuery: false,
          initialBvid: requestedBvid,
          desktop: PlatformUtils.isDesktop,
        ),
        tag: heroTag,
        permanent: PlatformUtils.isDesktop,
      );
      relatedCtr.queryData().whenComplete(() {
        if (!isClosed && bvid == requestedBvid) playRelated();
      });
      return false;
    }

    if (relatedCtr.loadingState.value case Success(:final response)) {
      final firstItem = response?.firstOrNull;
      if (firstItem == null) {
        SmartDialog.showToast(
          Get.context!.l10n.videoNoRelatedVideosStopAutoplay,
        );
        return false;
      }
      onChangeEpisode(
        BaseEpisodeItem(
          aid: firstItem.aid,
          bvid: firstItem.bvid,
          cid: firstItem.cid,
          cover: firstItem.cover,
        ),
      );
      return true;
    }

    return false;
  }

  // ai总结
  static Future<AiConclusionResult?> getAiConclusion(
    String bvid,
    int cid,
    int? mid,
  ) async {
    final l10n = Get.context!.l10n;
    if (!Accounts.heartbeat.isLogin) {
      SmartDialog.showToast(l10n.accountPleaseSignIn);
      return null;
    }
    SmartDialog.showLoading(msg: l10n.videoLoadingAiSummary);
    final res = await VideoHttp.aiConclusion(
      bvid: bvid,
      cid: cid,
      upMid: mid,
    );
    SmartDialog.dismiss();
    if (res case Success(:final response)) {
      return response.modelResult;
    } else if (res is Error && res.code == 1) {
      SmartDialog.showToast(l10n.videoAiProcessing);
    } else {
      SmartDialog.showToast(l10n.videoAiSummaryNotSupported);
    }
    return null;
  }

  Future<void> aiConclusion() async {
    aiConclusionResult = await getAiConclusion(
      bvid,
      cid.value,
      videoDetail.value.owner?.mid,
    );
  }

  @override
  void onClose() {
    indexNotifier.dispose();
    super.onClose();
  }
}
