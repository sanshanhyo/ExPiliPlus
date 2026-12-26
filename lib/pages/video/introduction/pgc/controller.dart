import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/dialog/simple_dialog_option.dart';
import 'package:ex_piliplus/http/constants.dart';
import 'package:ex_piliplus/http/fav.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/pgc.dart';
import 'package:ex_piliplus/http/search.dart';
import 'package:ex_piliplus/http/video.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/pgc_episode_type.dart';
import 'package:ex_piliplus/models/common/video/source_type.dart';
import 'package:ex_piliplus/models/common/video/video_type.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/episode.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/result.dart';
import 'package:ex_piliplus/models_new/video/video_detail/episode.dart'
    hide EpisodeItem;
import 'package:ex_piliplus/models_new/video/video_detail/stat_detail.dart';
import 'package:ex_piliplus/pages/common/common_intro_controller.dart';
import 'package:ex_piliplus/pages/dynamics_repost/view.dart';
import 'package:ex_piliplus/pages/video/reply/controller.dart';
import 'package:ex_piliplus/plugin/pl_player/models/play_repeat.dart';
import 'package:ex_piliplus/services/service_locator.dart';
import 'package:ex_piliplus/utils/feed_back.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/localized_server_text.dart';
import 'package:ex_piliplus/utils/global_data.dart';
import 'package:ex_piliplus/utils/id_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/share_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:ex_piliplus/utils/android/android_helper.dart';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

typedef OnChangePgcEpisode = Function(
  BaseEpisodeItem episode, {
  PgcEpisodeType? episodeType,
});

class PgcIntroController extends CommonIntroController {
  late int seasonId;
  late int epId;

  String localizedPgcType(AppLocalizations l10n) =>
      pgcItem.type == 1 || pgcItem.type == 4
      ? l10n.videoFollowAnime
      : l10n.videoFollowSeries;

  late final bool isPgc;
  late PgcInfoModel pgcItem;
  late PgcEpisodeType episodeType;

  ScrollController? seasonController;

  @override
  (Object, int) get getFavRidType => (epId, 24);

  @override
  StatDetail? getStat() => pgcItem.stat;

  late final RxBool isFollowed = false.obs;
  late final RxInt followStatus = (-1).obs;
  late final RxBool isFav = (pgcItem.userStatus?.favored == 1).obs;

  late int seasonIndex = 0;
  late int episodeIndex = 0;
  late int sectionIndex = 0;
  late int pvIndex = 0;

  late final _replyCtr = Get.find<VideoReplyController>(tag: heroTag);

  @override
  void onInit() {
    final args = Get.arguments;
    seasonId = args['seasonId'];
    epId = args['epId'];
    isPgc = args['videoType'] == VideoType.pgc;
    pgcItem = args['pgcItem'];
    if (args['sectionIndex'] case final int value) {
      episodeType = .section;
      sectionIndex = value;
    } else {
      episodeType = .episode;
    }

    super.onInit();

    seasonIndex =
        pgcItem.seasons?.indexWhere((e) => e.seasonId == seasonId) ?? 0;
    _updateEpisodeIndex(cid.value);

    _onGetPgcInfo();
  }

  void _onGetPgcInfo() {
    if (isPgc) {
      if (isLogin) {
        queryIsFollowed();
        queryPgcLikeCoinFav();
      }
      queryVideoTags();
    }
  }

  // 获取点赞/投币/收藏状态
  Future<void> queryPgcLikeCoinFav() async {
    final targetBvid = bvid;
    final targetEpId = epId;
    final result = await VideoHttp.pgcLikeCoinFav(epId: targetEpId);
    if (isClosed || targetBvid != bvid || targetEpId != epId) {
      return;
    }
    if (result case Success(:final response)) {
      final hasLike = response.like == 1;
      final hasFav = response.favorite == 1;
      late final stat = pgcItem.stat;
      if (hasLike) {
        stat?.like = math.max(1, stat.like);
      }
      if (hasFav) {
        stat?.favorite = math.max(1, stat.favorite);
      }
      this.hasLike.value = hasLike;
      coinNum.value = response.coinNumber!;
      this.hasFav.value = hasFav;
      await tryAutoLikeOpenedVideo(targetBvid: targetBvid, stat: stat);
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
    final newVal = !hasLike.value;
    final result = await VideoHttp.likeVideo(bvid: bvid, type: newVal);
    if (result case Success(:final response)) {
      SmartDialog.showToast(newVal ? response : l10n.videoUnlikeSucceeded);
      pgcItem.stat?.like += newVal ? 1 : -1;
      hasLike.value = newVal;
    } else {
      result.toast();
    }
  }

  @override
  int get copyright => 1;

  // 分享视频
  @override
  void actionShareVideo(BuildContext context) {
    final l10n = context.l10n;
    String videoUrl =
        '${HttpString.baseUrl}/bangumi/play/ep$epId${videoDetailCtr.playedTimePos(false)}';
    showGlassDialog(
      context: context,
      builder: (_) => SimpleDialog(
        clipBehavior: Clip.hardEdge,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          DialogOption(
            child: Text(
              l10n.commonCopyLink,
              style: const TextStyle(fontSize: 14),
            ),
            onPressed: () {
              Get.back();
              Utils.copyText(videoUrl);
            },
          ),
          DialogOption(
            child: Text(
              l10n.commonOpenInAnotherApp,
              style: const TextStyle(fontSize: 14),
            ),
            onPressed: () {
              Get.back();
              PiliAndroidHelper.openUrl(videoUrl);
            },
          ),
          if (PlatformUtils.isMobile)
            DialogOption(
              child: Text(
                l10n.videoShareVideo,
                style: const TextStyle(fontSize: 14),
              ),
              onPressed: () {
                final item = findEpisode(cid.value);
                Get.back();
                ShareUtils.shareText(
                  '${pgcItem.title} ${item.showTitle}'
                  ' - $videoUrl',
                );
              },
            ),
          if (isLogin)
            DialogOption(
              child: Text(
                l10n.videoShareToFeed,
                style: const TextStyle(fontSize: 14),
              ),
              onPressed: () {
                Get.back();
                final item = findEpisode(cid.value);
                showGlassSheet(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  enableDrag: !PlatformUtils.isMobile,
                  isDismissible: !PlatformUtils.isMobile,
                  builder: (context) => RepostPanel(
                    rid: epId,
                    /*
                    1：番剧 // 4097
                    2：电影 // 4098
                    3：纪录片 // 4101
                    4：国创 // 4100
                    5：电视剧 // 4099
                    6：漫画
                    7：综艺 // 4099
                  */
                    dynType: switch (pgcItem.type) {
                      1 => 4097,
                      2 => 4098,
                      3 => 4101,
                      4 => 4100,
                      5 || 7 => 4099,
                      _ => -1,
                    },
                    pic: pgcItem.cover,
                    title: '${pgcItem.title}\n${item.showTitle}',
                    uname: '',
                    replyInfo: (
                      oid: videoDetailCtr.aid,
                      replyType: videoDetailCtr.videoType.replyType,
                    ),
                  ),
                );
              },
            ),
          if (isLogin)
            DialogOption(
              child: Text(
                l10n.videoShareToMessages,
                style: const TextStyle(fontSize: 14),
              ),
              onPressed: () {
                Get.back();
                try {
                  final item = findEpisode(cid.value);
                  final title =
                      item.shareCopy ??
                      '${pgcItem.title} ${item.showTitle ?? item.longTitle}';
                  PageUtils.pmShare(
                    context,
                    content: {
                      "id": epId.toString(),
                      "title": title,
                      "url": item.shareUrl,
                      "headline": title,
                      "source": 16,
                      "thumb": item.cover,
                      "source_desc": switch (pgcItem.type) {
                        1 => l10n.searchZoneAnime,
                        2 => l10n.searchZoneMovies,
                        3 => l10n.searchZoneDocumentary,
                        4 => l10n.searchZoneChineseAnimation,
                        5 => l10n.mediaTvSeries,
                        6 => l10n.mediaComics,
                        7 => l10n.mediaVarietyShows,
                        _ => null,
                      },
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

  void _updateEpisodeIndex(int cid) {
    final index = math.max(0, episodes.indexWhere((e) => e.cid == cid));
    if (episodeType == .episode) {
      episodeIndex = index;
      pvIndex = -1;
    } else {
      episodeIndex = -1;
      pvIndex = index;
    }
  }

  // 修改分P或番剧分集
  @override
  Future<bool> onChangeEpisode(
    BaseEpisodeItem episode, {
    PgcEpisodeType? episodeType,
    int? sectionIndex,
  }) async {
    final selection = videoDetailCtr.beginEpisodeSelection();
    try {
      final int epId = episode.epId ?? episode.id!;
      final String bvid = episode.bvid ?? this.bvid;
      final int aid = episode.aid ?? IdUtils.bv2av(bvid);
      final int? cid =
          episode.cid ?? await SearchHttp.ab2c(aid: aid, bvid: bvid);
      if (cid == null ||
          isClosed ||
          !videoDetailCtr.isCurrentEpisodeSelection(selection)) {
        return false;
      }
      final String? cover = episode.cover;

      // 重新获取视频资源
      this.epId = epId;
      if (episodeType != null) this.episodeType = episodeType;
      if (sectionIndex != null) this.sectionIndex = sectionIndex;

      _updateEpisodeIndex(cid);

      videoDetailCtr
        ..plPlayerController.pause()
        ..makeHeartBeat()
        ..onReset()
        ..epId = epId
        ..seasonId = seasonId
        ..bvid = bvid
        ..aid = aid
        ..cid.value = cid;
      final sourceLoad = videoDetailCtr.queryVideoUrl();
      if (cover != null && cover.isNotEmpty) {
        videoDetailCtr.cover.value = cover;
      }

      // 重新请求评论
      if (videoDetailCtr.showReply) {
        try {
          _replyCtr.reloadForSubjectChange();
        } catch (_) {}
      }

      if (isPgc && isLogin) {
        queryPgcLikeCoinFav();
      }

      hasLater.value = videoDetailCtr.sourceType == SourceType.watchLater;
      queryOnlineTotal();
      queryVideoIntro(episode as EpisodeItem);
      await sourceLoad;
      return videoDetailCtr.isCurrentEpisodeSelection(selection);
    } catch (e) {
      if (kDebugMode) rethrow;
      return false;
    }
  }

  // 追番
  Future<void> pgcAdd() async {
    final result = await VideoHttp.pgcAdd(seasonId: pgcItem.seasonId);
    if (result case Success(:final response)) {
      isFollowed.value = true;
      followStatus.value = 2;
      SmartDialog.showToast(response);
    } else {
      result.toast();
    }
  }

  // 取消追番
  Future<void> pgcDel() async {
    final result = await VideoHttp.pgcDel(seasonId: pgcItem.seasonId);
    if (result case Success(:final response)) {
      isFollowed.value = false;
      SmartDialog.showToast(response);
    } else {
      result.toast();
    }
  }

  Future<void> pgcUpdate(int status) async {
    final result = await VideoHttp.pgcUpdate(
      seasonId: pgcItem.seasonId.toString(),
      status: status,
    );
    if (result case Success(:final response)) {
      followStatus.value = status;
      SmartDialog.showToast(response);
    } else {
      result.toast();
    }
  }

  @override
  bool prevPlay() {
    final episodes = this.episodes;
    int currentIndex = episodes.indexWhere(
      (e) => e.cid == videoDetailCtr.cid.value,
    );
    int prevIndex = currentIndex - 1;
    PlayRepeat playRepeat = videoDetailCtr.plPlayerController.playRepeat;
    if (prevIndex < 0) {
      if (playRepeat == PlayRepeat.listCycle) {
        prevIndex = episodes.length - 1;
      } else {
        return false;
      }
    }
    onChangeEpisode(episodes[prevIndex]);
    return true;
  }

  /// 列表循环或者顺序播放时，自动播放下一个；自动连播时，播放相关视频
  @override
  bool nextPlay() {
    try {
      final episodes = this.episodes;

      PlayRepeat playRepeat = videoDetailCtr.plPlayerController.playRepeat;

      int currentIndex = episodes.indexWhere(
        (e) => e.cid == videoDetailCtr.cid.value,
      );
      int nextIndex = currentIndex + 1;
      // 列表循环
      if (nextIndex >= episodes.length) {
        if (playRepeat == PlayRepeat.listCycle) {
          nextIndex = 0;
        } else {
          return false;
        }
      }
      onChangeEpisode(episodes[nextIndex]);
      return true;
    } catch (_) {
      return false;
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
    final result = await VideoHttp.pgcTriple(epId: epId, seasonId: seasonId);
    if (result case Success(:final response)) {
      late final stat = pgcItem.stat;
      if (response.like == 1 && !hasLike.value) {
        stat?.like++;
        hasLike.value = true;
      }
      if (response.coin == 1 && !hasCoin) {
        stat?.coin += 2;
        coinNum.value = 2;
        GlobalData().afterCoin(2);
      }
      if (response.favorite == 1 && !hasFav.value) {
        stat?.favorite++;
        hasFav.value = true;
      }
      if (!hasCoin) {
        SmartDialog.showToast(l10n.videoCoinFailed);
      } else {
        SmartDialog.showToast(l10n.videoGreatCoinedSucceeded);
      }
    } else {
      result.toast();
    }
  }

  Future<void> queryIsFollowed() async {
    // try {
    //   final result = await Request().get(
    //     'https://www.bilibili.com/bangumi/play/ss$seasonId',
    //   );
    //   dom.Document document = html_parser.parse(result.data);
    //   dom.Element? scriptElement =
    //       document.querySelector('script#__NEXT_DATA__');
    //   if (scriptElement != null) {
    //     dynamic scriptContent = jsonDecode(scriptElement.text);
    //     isFollowed.value =
    //         scriptContent['props']['pageProps']['followState']['isFollowed'];
    //     followStatus.value =
    //         scriptContent['props']['pageProps']['followState']['followStatus'];
    //   }
    // } catch (_) {}

    // ViewGrpc.view(bvid: bvid).then((res) {
    //   if (res.isSuccess) {
    //     ViewPgcAny view = ViewPgcAny.fromBuffer(res.data.supplement.value);
    //     final userStatus = view.ogvData.userStatus;
    //     isFollowed.value = userStatus.follow == 1;
    //     followStatus.value = userStatus.followStatus;
    //   }
    // });

    final res = await PgcHttp.seasonStatus(seasonId);
    if (res case Success(:final response)) {
      isFollowed.value = response['follow'] == 1;
      followStatus.value = response['follow_status'];
    }
  }

  List<EpisodeItem> get episodes {
    if (episodeType == .section) {
      return pgcItem.sections![sectionIndex].episodes!;
    }
    return pgcItem.episodes!;
  }

  EpisodeItem findEpisode(int cid) {
    return episodes.firstWhere((e) => e.cid == cid);
  }

  @override
  void queryVideoIntro([EpisodeItem? episode]) {
    episode ??= findEpisode(cid.value);
    videoDetail
      ..value.title = Get.context!.l10n.localizedEpisodeTitle(
        episode.showTitle ?? episode.title ?? '',
      )
      ..refresh();
    videoPlayerServiceHandler?.onVideoDetailChange(
      episode,
      cid.value,
      heroTag,
      artist: pgcItem.title,
    );
  }

  Future<void> onFavPugv(bool isFav) async {
    final res = isFav
        ? await FavHttp.delFavPugv(seasonId)
        : await FavHttp.addFavPugv(seasonId);
    if (res.isSuccess) {
      this.isFav.toggle();
      SmartDialog.showToast(
        isFav
            ? Get.context!.l10n.videoRemovedFromFavorites
            : Get.context!.l10n.videoAddedToFavorites,
      );
    } else {
      res.toast();
    }
  }

  bool _changingSeason = false;
  bool get changingSeason => _changingSeason;

  Future<bool> changeSeason(int seasonId, int seasonIndex) async {
    if (_changingSeason) return false;
    _changingSeason = true;
    SmartDialog.showLoading();
    try {
      final res = await SearchHttp.pgcInfo(seasonId: seasonId, epId: epId);
      if (res case Success(:final response)) {
        final (EpisodeItem? episode, int? sectionIndex) = response
            .findEpisode();
        if (episode != null) {
          pgcItem = response;
          this.seasonId = seasonId;
          this.seasonIndex = seasonIndex;
          this.sectionIndex = sectionIndex ?? 0;
          onChangeEpisode(
            episode,
            episodeType: sectionIndex != null ? .section : .episode,
          );
          _onGetPgcInfo();
          return true;
        } else {
          SmartDialog.showToast(Get.context!.l10n.videoNoEpisodes);
        }
      } else {
        res.toast();
      }
    } catch (_) {
    } finally {
      SmartDialog.dismiss();
      _changingSeason = false;
    }
    return false;
  }

  @override
  void onClose() {
    seasonController?.dispose();
    seasonController = null;
    super.onClose();
  }
}
