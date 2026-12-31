import 'package:yuri/common/widgets/glass_routes.dart';
import 'dart:async';
import 'dart:convert' show utf8, jsonDecode;
import 'dart:io' show File;
import 'dart:ui';

import 'package:dio/dio.dart' show CancelToken;
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/pair.dart';
import 'package:yuri/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:yuri/grpc/bilibili/app/listener/v1.pbenum.dart'
    show PlaylistSource;
import 'package:yuri/grpc/dm.dart';
import 'package:yuri/http/fav.dart';
import 'package:yuri/http/init.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/user.dart';
import 'package:yuri/http/video.dart';
import 'package:yuri/models/common/account_type.dart';
import 'package:yuri/models/common/sponsor_block/action_type.dart';
import 'package:yuri/models/common/sponsor_block/post_segment_model.dart';
import 'package:yuri/models/common/sponsor_block/segment_model.dart';
import 'package:yuri/models/common/sponsor_block/segment_type.dart';
import 'package:yuri/models/common/video/base_quality.dart';
import 'package:yuri/models/common/video/source_type.dart';
import 'package:yuri/models/common/video/video_decode_type.dart';
import 'package:yuri/models/common/video/video_type.dart';
import 'package:yuri/models/video/play/url.dart';
import 'package:yuri/models_new/download/bili_download_entry_info.dart';
import 'package:yuri/models_new/media_list/media_list.dart';
import 'package:yuri/models_new/sponsor_block/segment_item.dart';
import 'package:yuri/models_new/video/video_pbp/data.dart';
import 'package:yuri/models_new/video/video_play_info/subtitle.dart';
import 'package:yuri/models_new/video/video_stein_edgeinfo/data.dart';
import 'package:yuri/pages/audio/view.dart';
import 'package:yuri/pages/dlna/view.dart';
import 'package:yuri/pages/common/publish/publish_route.dart';
import 'package:yuri/pages/search/widgets/search_text.dart';
import 'package:yuri/pages/sponsor_block/block_mixin.dart';
import 'package:yuri/pages/video/introduction/pgc/controller.dart';
import 'package:yuri/pages/video/introduction/ugc/controller.dart';
import 'package:yuri/pages/video/medialist/view.dart';
import 'package:yuri/pages/video/note/view.dart';
import 'package:yuri/pages/video/playback_request.dart';
import 'package:yuri/pages/video/post_panel/view.dart';
import 'package:yuri/pages/video/send_danmaku/submission.dart';
import 'package:yuri/pages/video/send_danmaku/view.dart';
import 'package:yuri/pages/video/widgets/time_battery_mixin.dart';
import 'package:yuri/plugin/pl_player/controller.dart';
import 'package:yuri/plugin/pl_player/utils/playback_session.dart';
import 'package:yuri/plugin/pl_player/models/data_source.dart';
import 'package:yuri/plugin/pl_player/models/heart_beat_type.dart';
import 'package:yuri/plugin/pl_player/models/play_status.dart';
import 'package:yuri/services/lua/lua_content.dart';
import 'package:yuri/services/lua/lua_media_text.dart';
import 'package:yuri/services/lua/lua_text_resource.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/services/smart_skip/detector.dart';
import 'package:yuri/services/smart_skip/download_detector.dart';
import 'package:yuri/services/smart_skip/fallback.dart';
import 'package:yuri/services/smart_skip/service.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/plugin/pl_player/utils/playback_quality.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/extension/nested_scroll_ext.dart';
import 'package:yuri/utils/extension/num_ext.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/path_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/reply_scheme_helper.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:yuri/utils/subtitle_utils.dart';
import 'package:yuri/utils/theme_utils.dart';
import 'package:yuri/utils/utils.dart';
import 'package:yuri/utils/video_utils.dart';

import 'package:collection/collection.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart'
    show ExtendedNestedScrollViewState;
import 'package:flutter/foundation.dart' show kDebugMode, compute;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:media_kit/media_kit.dart' hide Subtitle;

typedef _PlayUrlTarget = ({
  String bvid,
  int cid,
  int? episodeId,
  int? seasonId,
  VideoType type,
  String? language,
});

typedef SubtitleData = ({bool isData, String id});

class VideoDetailController extends GetxController
    with GetTickerProviderStateMixin, BlockMixin {
  /// 路由传参
  late final Map args;
  final RxString _bvid = ''.obs;
  final RxInt _aid = 0.obs;
  String get bvid => _bvid.rawValue;
  set bvid(String value) => _bvid.value = value;
  int get aid => _aid.rawValue;
  set aid(int value) => _aid.value = value;
  ({String bvid, int aid}) get activeVideoIds =>
      (bvid: _bvid.value, aid: _aid.value);
  late final RxInt cid;
  int? epId;
  int? seasonId;
  int? pgcType;
  late final String heroTag;
  late final RxString cover;

  // 视频类型 默认投稿视频
  late final VideoType videoType;
  @override
  late final isUgc = videoType == VideoType.ugc;
  VideoType? _actualVideoType;
  late final ugcIntroCtr = Get.find<UgcIntroController>(tag: heroTag);
  late final pgcIntroCtr = Get.find<PgcIntroController>(tag: heroTag);

  // 页面来源 稍后再看 收藏夹
  late bool isPlayAll;
  late SourceType sourceType;
  late BiliDownloadEntryInfo entry;
  @override
  late bool isFileSource;
  late bool _mediaDesc = false;
  late final RxList<MediaListItemModel> mediaList = <MediaListItemModel>[].obs;
  late String watchLaterTitle;

  /// tabs相关配置
  late TabController tabCtr;

  // 请求返回的视频信息
  late PlayUrlModel data;
  final RxBool videoState = false.obs;

  /// 播放器配置 画质 音质 解码格式
  final Rxn<VideoQuality> currentVideoQa = Rxn<VideoQuality>();
  AudioQuality? currentAudioQa;
  late VideoDecodeFormatType currentDecodeFormats;

  // 是否开始自动播放 存在多p的情况下，第二p需要为true
  final RxBool _autoPlay = Pref.autoPlayEnable.obs;

  final videoPlayerKey = GlobalKey();
  final childKey = GlobalKey<ScaffoldState>();

  final desktopWideMode = false.obs;
  VoidCallback? toggleDesktopWideMode;

  final plPlayerController = PlPlayerController.getInstance()
    ..brightness.value = -1;
  bool get setSystemBrightness => plPlayerController.setSystemBrightness;
  bool get removeSafeArea => plPlayerController.removeSafeArea;
  double get uiScale => plPlayerController.uiScale;

  late VideoItem firstVideo;
  String? videoUrl;
  String? audioUrl;
  Duration? defaultST;
  Duration? playedTime;
  final _playUrlRequest = PlaybackRequest<_PlayUrlTarget>();
  bool _resumePendingRequest = false;
  late final playbackSession = PlaybackSession(
    onRevoke: () {
      _resumePendingRequest = _playUrlRequest.isPending;
      _playUrlRequest.invalidate();
      _subtitleRequestGeneration++;
    },
  );

  /// An underlying playback page may be restored before its first URL resolved.
  bool resumePendingRequest() {
    if (!_resumePendingRequest || isClosed || !playbackSession.active) {
      return false;
    }
    _resumePendingRequest = false;
    unawaited(queryVideoUrl(fromReset: videoUrl != null));
    return true;
  }

  int _sourceRevision = 0;
  int _openedRevision = -1;
  int _episodeSelection = 0;
  int _subtitleRequestGeneration = 0;

  bool _isCurrentEpisode(int revision) =>
      !isClosed && _sourceRevision == revision;

  /// Multiple clicks may need to resolve a CID before they can load a source.
  int beginEpisodeSelection() => ++_episodeSelection;

  bool isCurrentEpisodeSelection(int selection) =>
      !isClosed && _episodeSelection == selection;

  bool get hasCurrentPlaybackSource =>
      !isClosed &&
      playbackSession.active &&
      _openedRevision == _sourceRevision &&
      plPlayerController.matchesPlaybackSource(bvid, cid.value);

  String playedTimePos(bool hasParams) {
    final pos = playedTime?.inMilliseconds;
    if (pos != null && pos > 0) {
      return '${hasParams ? '&' : '?'}t=${pos / 1000}';
    }
    return '';
  }

  // 亮度
  double? brightness;

  int? _rotate = PlatformUtils.isDesktop ? 0 : null;
  int calcRotate(int value) => (_rotate! + value) % 360;
  set rotate(int value) {
    if (_rotate == value) return;
    final player = plPlayerController.videoPlayerController;
    if (player == null) return;
    _rotate = value;
    player.setProperty('video-rotate', _rotate.toString());
  }

  late final headerCtrKey = GlobalKey<TimeBatteryMixin>();

  Box setting = GStorage.setting;

  // 预设的解码格式
  late List<VideoDecodeFormatType> preferCodecs =
      PlaybackQuality.standard.codecs;

  bool get showReply => isFileSource
      ? false
      : isUgc
      ? plPlayerController.showVideoReply
      : plPlayerController.showBangumiReply;

  bool get showRelatedVideo =>
      isFileSource ? false : plPlayerController.showRelatedVideo;

  ScrollController? introScrollCtr;
  ScrollController get effectiveIntroScrollCtr =>
      introScrollCtr ??= ScrollController();

  PlayerStatus? playerStatus;

  late final scrollKey = GlobalKey<ExtendedNestedScrollViewState>();
  late final RxBool isVertical;
  late final RxDouble scrollRatio = 0.0.obs;

  ScrollController? _scrollCtr;
  ScrollController get scrollCtr => _scrollCtr ??= ScrollController();

  late bool isExpanding = false;
  late bool isCollapsing = false;

  late double minVideoHeight;
  late double maxVideoHeight;
  late double videoHeight;
  late double animHeight;

  AnimationController? animController;
  AnimationController get animationController =>
      animController ??= (AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 200),
      )..addListener(_animListener));

  void refreshPage() {
    scrollKey.currentState?.refresh();
  }

  void _animListener() {
    if (animationController.isForwardOrCompleted) {
      _calcAnimHeight();
      refreshPage();
    }
  }

  void _calcAnimHeight() {
    if (isExpanding) {
      animHeight = clampDouble(
        videoHeight * animationController.value,
        kToolbarHeight,
        videoHeight,
      );
    } else if (isCollapsing) {
      animHeight = clampDouble(
        maxVideoHeight -
            (maxVideoHeight - minVideoHeight) * animationController.value,
        minVideoHeight,
        maxVideoHeight,
      );
    }
  }

  void animToTop() {
    scrollKey.currentState?.animToTop();
  }

  bool _needAnimOnDimensionChanged(bool isVertical) {
    if (isFullScreen) {
      if (PlatformUtils.isMobile) {
        plPlayerController.changeOrientation(isVertical: isVertical);
      }
      return false;
    }
    return true;
  }

  @pragma('vm:notify-debugger-on-exception')
  void _setVideoHeight() {
    try {
      var width = firstVideo.width;
      var height = firstVideo.height;
      if (width == null || height == null) {
        if (isUgc && !isFileSource) {
          final cid = this.cid.value;
          final part = ugcIntroCtr.videoDetail.value.pages?.firstWhereOrNull(
            (e) => e.cid == cid,
          );
          if (part != null) {
            final dimension = part.dimension!;
            width = dimension.width!;
            height = dimension.height!;
          } else {
            return;
          }
        } else {
          return;
        }
      }
      final isVertical = height > width;
      if (_scrollCtr?.hasClients != true) {
        videoHeight = isVertical ? maxVideoHeight : minVideoHeight;
        if (this.isVertical.value != isVertical) {
          this.isVertical.value = isVertical;
          _needAnimOnDimensionChanged(isVertical);
        }
        return;
      }
      if (this.isVertical.value != isVertical) {
        this.isVertical.value = isVertical;
        double videoHeight = isVertical ? maxVideoHeight : minVideoHeight;
        if (this.videoHeight != videoHeight) {
          if (videoHeight > this.videoHeight) {
            // current minVideoHeight
            if (_needAnimOnDimensionChanged(isVertical)) {
              isExpanding = true;
              animationController.forward(
                from: (minVideoHeight - scrollCtr.offset) / maxVideoHeight,
              );
            }
            this.videoHeight = maxVideoHeight;
          } else {
            // current maxVideoHeight
            final currentHeight = (maxVideoHeight - scrollCtr.offset)
                .toPrecision(2);
            double minVideoHeightPrecise = minVideoHeight.toPrecision(2);
            if (currentHeight == minVideoHeightPrecise) {
              this.videoHeight = minVideoHeight;
              if (_needAnimOnDimensionChanged(isVertical)) {
                isExpanding = true;
                animationController.forward(from: 1);
              }
            } else if (currentHeight < minVideoHeightPrecise) {
              // expand
              if (_needAnimOnDimensionChanged(isVertical)) {
                isExpanding = true;
                animationController.forward(
                  from: currentHeight / minVideoHeight,
                );
              }
              this.videoHeight = minVideoHeight;
            } else {
              // collapse
              if (_needAnimOnDimensionChanged(isVertical)) {
                isCollapsing = true;
                animationController.forward(
                  from: scrollCtr.offset / (maxVideoHeight - minVideoHeight),
                );
              }
              this.videoHeight = minVideoHeight;
            }
          }
        }
      } else {
        if (scrollCtr.offset != 0) {
          isExpanding = true;
          animationController.forward(from: 1 - scrollCtr.offset / videoHeight);
        }
      }
    } catch (_) {}
  }

  final isLoginVideo = Accounts.get(AccountType.video).isLogin;

  late final watchProgress = GStorage.watchProgress;
  void cacheLocalProgress() {
    if (plPlayerController.cid == cid.value &&
        plPlayerController.playerStatus.isCompleted) {
      watchProgress.put(cid.value.toString(), entry.totalTimeMilli);
    } else if (playedTime case final playedTime?) {
      watchProgress.put(cid.value.toString(), playedTime.inMilliseconds);
    }
  }

  int _localSkipRequest = 0;

  Future<void> _initLocalSkipIfNeeded() async {
    final request = ++_localSkipRequest;
    resetBlock();
    final localEntry = entry;
    final cached = localEntry.segments ?? const <SegmentItemModel>[];
    if (localEntry.pageData == null) {
      if (plPlayerController.enablePgcSkip && cached.isNotEmpty) {
        handleSBData(cached);
      }
      return;
    }

    final community = cached.where((item) => !item.isLocal).toList();
    final local = cached.where((item) => item.isCurrentSmartSkip).toList();
    final enabledCommunityCategories = plPlayerController.enableSponsorBlock
        ? plPlayerController.enableList
        : const <String>{};
    final hasCommunityAds = SmartSkipFallback.hasAdResult(
      community,
      enabledCommunityCategories: enabledCommunityCategories,
    );
    handleSBData([...community, ...local]);
    if (!plPlayerController.enableBiliSmartSkip ||
        hasCommunityAds ||
        local.isNotEmpty) {
      return;
    }
    try {
      final detected = await SmartSkipDownloadDetector.detect(localEntry);
      if (isClosed ||
          request != _localSkipRequest ||
          !identical(entry, localEntry) ||
          !plPlayerController.enableBiliSmartSkip) {
        return;
      }
      handleSBData(
        SmartSkipFallback.merge(
          community,
          detected,
          enabledCommunityCategories: plPlayerController.enableSponsorBlock
              ? plPlayerController.enableList
              : const <String>{},
        ),
        replace: true,
      );
    } catch (error) {
      if (kDebugMode) debugPrint('offline skip detection unavailable: $error');
    }
  }

  void initFileSource(BiliDownloadEntryInfo entry) {
    this.entry = entry;
    // viewPoint
    if (plPlayerController.showViewPoints) {
      final viewPoints = entry.viewPoints;
      if (viewPoints != null && viewPoints.isNotEmpty) {
        try {
          final duration = (entry.totalTimeMilli / 1000);
          viewPointList.value = viewPoints
              .map((e) => e.toSegment(duration))
              .toList();
        } catch (_) {
          if (kDebugMode) rethrow;
        }
      }
    }
    // subtitle
    final subtitles = entry.subtitles;
    if (subtitles != null && subtitles.isNotEmpty) {
      this.subtitles.assignAll(subtitles);
      vttSubtitlesIndex.value = 0;
    }
    // volume
    volume = entry.volume;
    firstVideo = VideoItem(
      id: entry.preferedVideoQuality,
      quality: VideoQuality.fromCode(entry.preferedVideoQuality),
      width: entry.ep?.width ?? entry.pageData?.width ?? 1,
      height: entry.ep?.height ?? entry.pageData?.height ?? 1,
    );
    if (watchProgress.get(cid.value.toString()) case final int progress?) {
      if (progress >= entry.totalTimeMilli - 400) {
        defaultST = Duration.zero;
      } else {
        defaultST = Duration(milliseconds: progress);
      }
    } else {
      defaultST = Duration.zero;
    }
    data = PlayUrlModel(timeLength: entry.totalTimeMilli);
    unawaited(_initLocalSkipIfNeeded());
    _setVideoHeight();
  }

  @override
  void onInit() {
    super.onInit();
    args = Get.arguments;
    videoType = args['videoType'];
    if (videoType == VideoType.pgc) {
      if (!isLoginVideo) {
        _actualVideoType = VideoType.ugc;
      }
    }

    _bvid.value = args['bvid'];
    _aid.value = args['aid'];
    cid = RxInt(args['cid']);
    epId = args['epId'];
    seasonId = args['seasonId'];
    pgcType = args['pgcType'];
    heroTag = args['heroTag'];
    cover = RxString(args['cover'] ?? '');
    isVertical = RxBool(args['isVertical'] ?? false);

    sourceType = args['sourceType'] ?? SourceType.normal;
    isFileSource = sourceType == SourceType.file;
    isPlayAll = sourceType != SourceType.normal && !isFileSource;
    if (isFileSource) {
      initFileSource(args['entry']);
    } else if (isPlayAll) {
      watchLaterTitle = args['favTitle'];
      _mediaDesc = args['desc'];
      getMediaList();
    }

    tabCtr = TabController(
      length: 2,
      vsync: this,
      initialIndex: Pref.defaultShowComment || args.containsKey(rootRpIdKey)
          ? 1
          : 0,
    );
  }

  Future<void> getMediaList({
    bool isReverse = false,
    bool isLoadPrevious = false,
  }) async {
    final count = args['count'];
    if (!isReverse && count != null && mediaList.length >= count) {
      return;
    }
    final res = await UserHttp.getMediaList(
      type: args['mediaType'] ?? sourceType.mediaType,
      bizId: args['mediaId'] ?? -1,
      ps: 20,
      direction: isLoadPrevious ? true : false,
      oid: isReverse
          ? null
          : mediaList.isEmpty
          ? args['isContinuePlaying'] == true
                ? args['oid']
                : null
          : isLoadPrevious
          ? mediaList.first.aid
          : mediaList.last.aid,
      otype: isReverse
          ? null
          : mediaList.isEmpty
          ? null
          : isLoadPrevious
          ? mediaList.first.type
          : mediaList.last.type,
      desc: _mediaDesc,
      sortField: args['sortField'] ?? 1,
      withCurrent: mediaList.isEmpty && args['isContinuePlaying'] == true
          ? true
          : false,
    );
    if (res case Success(:final response)) {
      if (response.mediaList.isNotEmpty) {
        if (isReverse) {
          mediaList.value = response.mediaList;
          for (final item in mediaList) {
            if (item.cid != null) {
              try {
                ugcIntroCtr.onChangeEpisode(item);
              } catch (_) {}
              break;
            }
          }
        } else if (isLoadPrevious) {
          mediaList.insertAll(0, response.mediaList);
        } else {
          mediaList.addAll(response.mediaList);
        }
      }
    } else {
      res.toast();
    }
  }

  void showMediaListPanel(BuildContext context) {
    if (mediaList.isNotEmpty) {
      Widget panel() => MediaListPanel(
        mediaList: mediaList,
        onChangeEpisode: (episode) {
          try {
            ugcIntroCtr.onChangeEpisode(episode);
          } catch (_) {}
        },
        panelTitle: watchLaterTitle,
        bvid: bvid,
        count: args['count'],
        loadMoreMedia: getMediaList,
        desc: _mediaDesc,
        onReverse: () {
          _mediaDesc = !_mediaDesc;
          getMediaList(isReverse: true);
        },
        loadPrevious: args['isContinuePlaying'] == true
            ? () => getMediaList(isLoadPrevious: true)
            : null,
        onDelete:
            sourceType == SourceType.watchLater ||
                (sourceType == SourceType.fav && args['isOwner'] == true)
            ? (item, index) async {
                if (sourceType == SourceType.watchLater) {
                  final res = await UserHttp.toViewDel(aids: item.aid!);
                  if (res.isSuccess) {
                    mediaList.removeAt(index);
                  }
                } else {
                  final res = await FavHttp.favVideo(
                    resources: '${item.aid}:${item.type}',
                    delIds: '${args['mediaId']}',
                  );
                  if (res.isSuccess) {
                    mediaList.removeAt(index);
                    if (context.mounted) {
                      SmartDialog.showToast(
                        context.l10n.videoRemovedFromFavorites,
                      );
                    }
                  } else {
                    res.toast();
                  }
                }
              }
            : null,
      );
      if (plPlayerController.isFullScreen.value || showVideoSheet) {
        PageUtils.showVideoBottomSheet(
          context,
          child: plPlayerController.darkVideoPage
              ? Theme(data: ThemeUtils.darkTheme, child: panel())
              : panel(),
        );
      } else {
        childKey.currentState?.showBottomSheet(
          backgroundColor: Colors.transparent,
          constraints: const BoxConstraints(),
          (context) => panel(),
        );
      }
    } else {
      getMediaList();
    }
  }

  bool isPortrait = true;

  bool get horizontalScreen => plPlayerController.horizontalScreen;

  bool get showVideoSheet =>
      (!horizontalScreen && !isPortrait) || plPlayerController.isDesktopPip;

  @override
  late final RxString videoLabel = ''.obs;
  @override
  int? get timeLength => data.timeLength;
  @override
  BlockConfigMixin get blockConfig => plPlayerController;
  @override
  bool get blockMediaReady => hasCurrentPlaybackSource;
  @override
  Player? get player => plPlayerController.videoPlayerController;
  @override
  bool get isFullScreen => plPlayerController.isFullScreen.value;
  @override
  bool get autoPlay => _autoPlay.value;
  set autoPlay(bool value) => _autoPlay.value = value;
  @override
  bool get preInitPlayer => plPlayerController.preInitPlayer;
  @override
  int get currPosInMilliseconds =>
      defaultST?.inMilliseconds ?? plPlayerController.positionInMilliseconds;
  @override
  Future<void> seekTo(Duration duration) => plPlayerController.seekTo(duration);

  @override
  Widget buildItem(Object item, Animation<double> animation) {
    final theme = ThemeUtils.theme;
    final l10n = Get.context!.l10n;
    Widget buildLabel() {
      final remaining = item is SegmentModel
          ? promptCountdown[item.uuid]
          : null;
      final title = item is SegmentModel
          ? l10n.playerSkipSegment(item.segmentType.localizedShortTitle(l10n))
          : l10n.videoResumeAtPart((item as int) + 1);
      return SearchText(
        bgColor: theme.colorScheme.secondaryContainer.withValues(alpha: 0.8),
        textColor: theme.colorScheme.onSecondaryContainer,
        padding: const .symmetric(horizontal: 8, vertical: 4),
        fontSize: 14,
        text: remaining == null ? title : '$title ($remaining)',
        onTap: (_) {
          if (item is int) {
            try {
              final controller = Get.find<UgcIntroController>(tag: heroTag);
              final part = controller.videoDetail.value.pages![item];
              controller.onChangeEpisode(part);
              SmartDialog.showToast(l10n.videoJumpedToPart(item + 1));
            } catch (error) {
              if (kDebugMode) debugPrint('$error');
              SmartDialog.showToast(l10n.commonJumpFailed);
            }
            onRemoveItem(listData.indexOf(item), item);
          } else if (item is SegmentModel) {
            onSkip(item);
          }
        },
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: SlideTransition(
        position: animation.drive(
          Tween<Offset>(begin: const Offset(-1, 0), end: Offset.zero),
        ),
        child: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: GestureDetector(
            onHorizontalDragUpdate: (details) {
              if (details.delta.dx < 0) {
                onRemoveItem(listData.indexOf(item), item);
              }
            },
            child: item is SegmentModel
                ? MouseRegion(
                    onEnter: (_) => setSkipPromptHovered(item, true),
                    onExit: (_) => setSkipPromptHovered(item, false),
                    child: Obx(buildLabel),
                  )
                : buildLabel(),
          ),
        ),
      ),
    );
  }

  VideoDanmakuStyle? dmConfig;
  final savedDanmaku = RxnString();
  final desktopDanmakuSending = false.obs;

  /// 发送弹幕
  Future<void> showShootDanmakuSheet() async {
    final ownsPlayer = playbackSession.capture();
    final requestRevision = _sourceRevision;
    final targetBvid = bvid;
    final targetCid = cid.value;
    bool canSend() =>
        ownsPlayer() &&
        !isClosed &&
        _sourceRevision == requestRevision &&
        bvid == targetBvid &&
        cid.value == targetCid &&
        (requestRevision == 0 && !isQuerying || hasCurrentPlaybackSource);
    if (!canSend()) return;
    if (plPlayerController.dmState.contains(cid.value)) {
      SmartDialog.showToast(
        Get.context!.l10n.playerUploaderDisabledDanmaku,
      );
      return;
    }
    final isPlaying =
        _autoPlay.value && plPlayerController.playerStatus.isPlaying;
    if (isPlaying) {
      await plPlayerController.pause();
    }
    if (!canSend()) return;
    await Get.key.currentState!.push(
      PublishRoute(
        pageBuilder: (buildContext, animation, secondaryAnimation) {
          final child = SendDanmakuPanel(
            cid: targetCid,
            bvid: targetBvid,
            progress: hasCurrentPlaybackSource
                ? plPlayerController.positionInMilliseconds
                : 0,
            initialValue: savedDanmaku.value,
            canSend: canSend,
            onSave: (danmaku) {
              if (canSend()) savedDanmaku.value = danmaku;
            },
            onSuccess: (danmakuModel) {
              if (!canSend()) return;
              savedDanmaku.value = null;
              plPlayerController.danmakuController?.addDanmaku(danmakuModel);
            },
            dmConfig: dmConfig,
            onSaveDmConfig: (dmConfig) => this.dmConfig = dmConfig,
          );
          if (PlatformUtils.isDesktop || plPlayerController.darkVideoPage) {
            return Theme(data: ThemeUtils.darkTheme, child: child);
          }
          return child;
        },
      ),
    );
    if (isPlaying && canSend()) {
      plPlayerController.play();
    }
  }

  VideoItem findVideoByQa(int qa, {bool setCodecs = false}) {
    /// 根据currentVideoQa和currentDecodeFormats 重新设置videoUrl
    final videoList = data.dash!.video!.where((i) => i.id == qa).toList();

    final currentCodes = currentDecodeFormats.codes;
    VideoItem? bestVideo;
    int bestIndex = preferCodecs.length;
    for (final video in videoList) {
      final codecs = video.codecs!;
      if (currentCodes.any(codecs.startsWith)) {
        return video;
      }
      for (int i = 0; i < bestIndex; i++) {
        if (preferCodecs[i].codes.any(codecs.startsWith)) {
          bestIndex = i;
          bestVideo = video;
          break;
        }
      }
    }

    if (setCodecs) {
      if (bestIndex < preferCodecs.length) {
        currentDecodeFormats = preferCodecs[bestIndex];
      } else {
        currentDecodeFormats = VideoDecodeFormatType.fromString(
          videoList.first.codecs!,
        );
      }
    }

    return bestVideo ?? videoList.first;
  }

  /// 更新画质、音质
  void updatePlayer() {
    final currentVideoQa = this.currentVideoQa.value;
    if (currentVideoQa == null || videoUrl == null) return;
    _autoPlay.value = true;
    if (hasCurrentPlaybackSource) {
      playedTime = plPlayerController.videoPlayerController?.state.position;
    }
    plPlayerController
      ..isBuffering.value = false
      ..buffered.value = 0;

    firstVideo = findVideoByQa(currentVideoQa.code, setCodecs: true);
    videoUrl = VideoUtils.getCdnUrl(firstVideo.playUrls);

    /// 根据currentAudioQa 重新设置audioUrl
    if (currentAudioQa != null) {
      final firstAudio = data.dash!.audio!.firstWhere(
        (i) => i.id == currentAudioQa!.code,
        orElse: () => data.dash!.audio!.first,
      );
      audioUrl = VideoUtils.getCdnUrl(firstAudio.playUrls, isAudio: true);
    }

    playerInit();
  }

  Future<void>? initPlayerIfNeeded(
    bool autoFullScreenFlag, {
    bool Function()? isCurrent,
  }) {
    if (_autoPlay.value ||
        (plPlayerController.preInitPlayer && !plPlayerController.processing) &&
            (isFileSource
                ? true
                : videoPlayerKey.currentState?.mounted == true)) {
      return playerInit(
        autoFullScreenFlag: autoFullScreenFlag && _autoPlay.value,
        isCurrent: isCurrent,
      );
    }
    return null;
  }

  Future<void> playerInit({
    bool? autoplay,
    Duration? resumeAt,
    bool autoFullScreenFlag = false,
    bool Function()? isCurrent,
  }) async {
    final ownsPlayer = playbackSession.capture();
    final revision = _sourceRevision;
    final targetBvid = bvid;
    final targetCid = cid.value;
    bool canOpen() =>
        ownsPlayer() &&
        !isClosed &&
        revision == _sourceRevision &&
        bvid == targetBvid &&
        cid.value == targetCid &&
        (isCurrent?.call() ?? true);
    if (!canOpen() || (!isFileSource && videoUrl == null)) return;
    Duration? seek = resumeAt;
    if (seek == null) {
      seek = defaultST ?? playedTime;
      if (seek == .zero) seek = null;
      seek ??= getFirstSegment();
    }
    await plPlayerController.setDataSource(
      isFileSource
          ? FileSource(
              dir: args['dirPath'],
              typeTag: entry.typeTag!,
              isMp4: entry.mediaType == 1,
              hasDashAudio: entry.hasDashAudio,
            )
          : NetworkSource(
              videoSource: videoUrl!,
              audioSource: audioUrl,
            ),
      seekTo: seek,
      duration: data.timeLength == null
          ? null
          : Duration(milliseconds: data.timeLength!),
      isVertical: isVertical.value,
      aid: aid,
      bvid: targetBvid,
      cid: targetCid,
      reportOpen: revision != _openedRevision,
      publicTitle: () => isUgc
          ? ugcIntroCtr.videoDetail.value.title
          : pgcIntroCtr.videoDetail.value.title,
      autoplay: autoplay ?? _autoPlay.value,
      epid: isUgc ? null : epId,
      seasonId: isUgc ? null : seasonId,
      pgcType: isUgc ? null : pgcType,
      videoType: videoType,
      onInit: () {
        if (!canOpen()) return;
        _openedRevision = revision;
        videoState.value = true;
        setSubtitle(vttSubtitlesIndex.value);
      },
      width: firstVideo.width,
      height: firstVideo.height,
      volume: volume,
      autoFullScreenFlag: autoFullScreenFlag,
      rotate: _rotate,
      isCurrent: canOpen,
    );

    if (!canOpen() || !hasCurrentPlaybackSource) return;

    if (plPlayerController.enableBlock) {
      initSkip();
    }

    if (!isFileSource) {
      if (vttSubtitlesIndex.value == -1) {
        _queryPlayInfo();
      }

      if (plPlayerController.showDmChart && dmTrend.value == null) {
        _getDmTrend();
      }
    }

    defaultST = null;
  }

  bool get isQuerying => _playUrlRequest.isPending;

  final languages = Rxn<List<LanguageItem>>();
  final currLang = Rxn<String>();
  void setLanguage(String language) {
    if (currLang.value == language) return;
    if (!isLoginVideo) {
      SmartDialog.showToast(Get.context!.l10n.accountPleaseSignIn);
      return;
    }
    currLang.value = language;
    queryVideoUrl(fromReset: true);
  }

  Future<LoadingState<PlayUrlModel>> _getVideoUrl(
    _PlayUrlTarget target,
    int quality,
    CancelToken cancelToken,
  ) {
    return VideoHttp.videoUrl(
      cancelToken: cancelToken,
      cid: target.cid,
      bvid: target.bvid,
      qn: quality,
      epid: target.episodeId,
      seasonId: target.seasonId,
      tryLook: plPlayerController.tryLook,
      videoType: target.type,
      language: target.language,
      voiceBalance: plPlayerController.enableAudioNormalization,
    );
  }

  Future<void> _supplementVideoQualities(
    _PlayUrlTarget target,
    PlayUrlModel candidate,
    CancelToken cancelToken,
  ) async {
    final quality = candidate.missingVideoQualityBelowHighest;
    if (quality == -1) return;
    final result = await _getVideoUrl(target, quality, cancelToken);
    if (result case Success(:final response)) {
      candidate.dash!.video!.merge(response.dash?.video);
    }
  }

  Volume? volume;

  Future<void> refreshPlayback() async {
    if (isFileSource || isQuerying || plPlayerController.processing) return;
    await queryVideoUrl(fromReset: true);
  }

  // 视频链接
  /// TODO: merge [DownloadHttp.getVideoUrl].
  Future<void> queryVideoUrl({
    bool fromReset = false,
    bool autoFullScreenFlag = false,
  }) async {
    if (isClosed || !playbackSession.active) return;
    if (isFileSource) {
      return initPlayerIfNeeded(autoFullScreenFlag);
    }
    final target = (
      bvid: bvid,
      cid: cid.value,
      episodeId: epId,
      seasonId: seasonId,
      type: _actualVideoType ?? videoType,
      language: currLang.value,
    );
    await _playUrlRequest.runCancelable(target, (isLatest, cancelToken) {
      bool isCurrent() =>
          !isClosed &&
          isLatest() &&
          target.bvid == bvid &&
          target.cid == cid.value &&
          target.episodeId == epId &&
          target.seasonId == seasonId;
      return _queryVideoUrl(
        target,
        fromReset,
        autoFullScreenFlag,
        isCurrent,
        cancelToken,
      );
    });
  }

  @pragma('vm:prefer-inline')
  Future<void> _queryVideoUrl(
    _PlayUrlTarget target,
    bool fromReset,
    bool autoFullScreenFlag,
    bool Function() isCurrent,
    CancelToken cancelToken,
  ) async {
    Future<void>? openSource() {
      // Read at handoff so a pause or seek during the request wins.
      if (fromReset && hasCurrentPlaybackSource) {
        return playerInit(
          autoplay: plPlayerController.playerStatus.isPlaying,
          resumeAt: Duration(
            milliseconds: plPlayerController.positionInMilliseconds,
          ),
          isCurrent: isCurrent,
        );
      }
      return initPlayerIfNeeded(autoFullScreenFlag, isCurrent: isCurrent);
    }

    if (!isCurrent()) return;
    if (!fromReset) {
      if (isUgc) {
        unawaited(querySponsorBlock(bvid: target.bvid, cid: target.cid));
      } else {
        resetBlock();
      }
    }
    if (PlaybackQuality.networkAware) {
      final quality = await PlaybackQuality.current();
      if (!isCurrent()) return;
      if (plPlayerController.cacheVideoQa == null) {
        plPlayerController
          ..cacheVideoQa = quality.video
          ..cacheAudioQa = quality.audio;
      }
      preferCodecs = quality.codecs;
    }

    final result = await _getVideoUrl(
      target,
      VideoQuality.hdrVivid.code,
      cancelToken,
    );
    if (!isCurrent()) return;

    if (result case Success(:final response)) {
      if (response.dash != null) {
        await _supplementVideoQualities(target, response, cancelToken);
      }
      if (!isCurrent()) return;
      data = response;

      languages.value = data.language?.items;
      currLang.value = data.curLanguage;

      volume = data.volume;

      if (!fromReset) {
        final progress = args.remove('progress');
        if (progress != null) {
          defaultST = Duration(milliseconds: progress);
        } else {
          defaultST = Duration(milliseconds: data.lastPlayTime);
        }
      }

      if (!isUgc && !fromReset && plPlayerController.enablePgcSkip) {
        if (data.clipInfoList case final clipInfoList?) {
          resetBlock();
          handleSBData(clipInfoList);
        }
      }

      if (data.acceptDesc?.contains('试看') == true) {
        SmartDialog.showToast(
          Get.context!.l10n.videoExclusiveTrial,
          displayTime: const Duration(seconds: 3),
        );
      }
      final dash = data.dash;
      if (dash == null) {
        if (data.durl case final durl?) {
          // it will cause all files to be opened simultaneously
          if (durl.length > 1) {
            // TODO: refa
            final sb = StringBuffer('edl://!no_clip;!no_chapters;');
            for (var i in durl) {
              final video = VideoUtils.getCdnUrl(i.playUrls);
              sb.write('%${video.length}%$video,length=${i.length! / 1000};');
            }
            videoUrl = sb.toString();
          } else {
            videoUrl = VideoUtils.getCdnUrl(durl.single.playUrls);
          }

          audioUrl = '';
          currentAudioQa = null;

          // 实际为FLV/MP4格式，但已被淘汰，这里仅做兜底处理
          final videoQuality = VideoQuality.fromFormat(
            data.quality!,
            data.supportFormats,
          );
          firstVideo = VideoItem(
            id: data.quality!,
            baseUrl: videoUrl,
            codecs: 'avc1',
            quality: videoQuality,
          );
          _setVideoHeight();
          currentDecodeFormats = VideoDecodeFormatType.AVC;
          currentVideoQa.value = videoQuality;
          await openSource();
          return;
        } else {
          SmartDialog.showToast(Get.context!.l10n.videoResourceUnavailable);
          _autoPlay.value = false;
          videoState.value = false;
          if (plPlayerController.isFullScreen.value) {
            plPlayerController.triggerFullScreen(status: false);
          }
          return;
        }
      }

      final video = dash.video;
      if (video == null || video.isEmpty) {
        Utils.reportError(
          'null or empty dash video:\n'
          'bvid: $bvid, cid: $cid, seasonId: $seasonId, epId: $epId, '
          'videoType: $_actualVideoType',
        );
        return;
      }
      final cacheVideoQa = plPlayerController.cacheVideoQa!;
      final (
        int targetQuality,
        FormatItem targetFormat,
        VideoDecodeFormatType targetDecode,
        VideoItem targetVideo,
      ) = VideoUtils.findTargetVideo(
        video,
        cacheVideoQa,
        response.acceptQuality,
        response.supportFormats!,
        preferCodecs,
      );
      firstVideo = targetVideo;
      currentDecodeFormats = targetDecode;
      currentVideoQa.value = VideoQuality.fromCode(targetQuality);
      _setVideoHeight();
      videoUrl = VideoUtils.getCdnUrl(firstVideo.playUrls);

      AudioItem? firstAudio;
      final audioList = dash.audio;
      if (audioList != null && audioList.isNotEmpty) {
        firstAudio = VideoUtils.findTargetAudio(
          audioList,
          plPlayerController.cacheAudioQa,
        );
        audioUrl = VideoUtils.getCdnUrl(firstAudio.playUrls, isAudio: true);
        currentAudioQa = AudioQuality.fromCode(firstAudio.id);
      } else {
        audioUrl = '';
        currentAudioQa = null;
      }
      await openSource();
    } else {
      _autoPlay.value = false;
      videoState.value = false;
      if (plPlayerController.isFullScreen.value) {
        plPlayerController.triggerFullScreen(status: false);
      }
      result.toast();
    }
  }

  late final List<PostSegmentModel> postList = <PostSegmentModel>[];
  void onBlock(BuildContext context) {
    if (!isUgc ||
        isFileSource ||
        !hasCurrentPlaybackSource ||
        !plPlayerController.enableSponsorBlock) {
      return;
    }
    if (postList.isEmpty) {
      postList.add(
        PostSegmentModel(
          segment: Pair(
            first: 0,
            second: plPlayerController.positionInMilliseconds / 1000,
          ),
          category: SegmentType.sponsor,
          actionType: ActionType.skip,
        ),
      );
    }
    if (plPlayerController.isFullScreen.value || showVideoSheet) {
      final child = PostPanel(
        enableSlide: false,
        videoDetailController: this,
        plPlayerController: plPlayerController,
      );
      PageUtils.showVideoBottomSheet(
        context,
        child: plPlayerController.darkVideoPage
            ? Theme(data: ThemeUtils.darkTheme, child: child)
            : child,
      );
    } else {
      childKey.currentState?.showBottomSheet(
        backgroundColor: Colors.transparent,
        constraints: const BoxConstraints(),
        (context) => PostPanel(
          videoDetailController: this,
          plPlayerController: plPlayerController,
        ),
      );
    }
  }

  late final showVP = true.obs;
  late final viewPointList = <ViewPointSegment>[].obs;

  final RxList<Subtitle> subtitles = RxList<Subtitle>();
  final Map<int, SubtitleData> vttSubtitles = {};
  late final vttSubtitlesIndex = (-1).obs;
  Future<SubtitleData?> loadFileSubtitle({
    required String path,
    required String fileName,
  }) async {
    SubtitleData? data;
    final generation = _sourceRevision;
    final length = subtitles.length;
    if (SubtitleUtils.isJson(fileName)) {
      final file = File(path);
      final stream = file.openRead().transform(utf8.decoder);
      final buffer = StringBuffer();
      await for (final chunk in stream) {
        if (!_isCurrentEpisode(generation)) return null;
        buffer.write(chunk);
      }
      if (!_isCurrentEpisode(generation)) return null;
      String sub = buffer.toString();
      sub = await compute<List, String>(
        SubtitleUtils.json2Vtt,
        jsonDecode(sub)['body'],
      );
      if (!_isCurrentEpisode(generation)) return null;
      data = (isData: true, id: sub);
      vttSubtitles[length] = data;
    } else {
      data = (isData: false, id: path);
      vttSubtitles[length] = data;
    }
    return data;
  }

  LuaTextResource luaTextResource() => LuaTextResource.video(
    aid: aid,
    bvid: bvid,
    cid: cid.value,
    detail: isUgc && Get.isRegistered<UgcIntroController>(tag: heroTag)
        ? ugcIntroCtr.videoDetail.rawValue
        : null,
  );

  Future<LuaTextResource> luaMediaResource() async {
    final current = luaTextResource();
    if ((current.ownerId ?? 0) > 0 || !isUgc ||
        !Get.isRegistered<UgcIntroController>(tag: heroTag)) {
      return current;
    }
    final pending = ugcIntroCtr.pendingPublicIntro;
    if (pending == null || pending.bvid != current.bvid) return current;
    try {
      final intro = await pending.request.timeout(const Duration(milliseconds: 250));
      return LuaTextResource.video(
        aid: current.id!, bvid: pending.bvid, cid: current.cid!,
        detail: intro.dataOrNull,
      );
    } catch (_) {
      return current;
    }
  }

  // 设定字幕轨道
  Future<void> setSubtitle(int index) async {
    final revision = _sourceRevision;
    if (!playbackSession.active) return;
    final selection = ++_subtitleRequestGeneration;
    bool isCurrent() =>
        _isCurrentEpisode(revision) && selection == _subtitleRequestGeneration;
    if (index <= 0) {
      await plPlayerController.videoPlayerController?.setSubtitleTrack(.no());
      if (isCurrent()) vttSubtitlesIndex.value = index;
      return;
    }
    if (index > subtitles.length) return;
    final rawSub = subtitles[index - 1];
    bool isSameSubtitle() =>
        isCurrent() &&
        index <= subtitles.length &&
        identical(subtitles[index - 1], rawSub);
    // Keep exports and local, manually loaded tracks untouched. A previous
    // selection must not pin a plugin's text after it has been disabled.
    final service = LuaService.instance;
    final transform =
        LuaService.supported &&
        !isFileSource &&
        rawSub is! LocalSubtitle &&
        rawSub.subtitleUrl?.isNotEmpty == true &&
        LuaMediaText(service).active('subtitle');
    final scriptRevision = service.revision;
    final videoAccount = Accounts.revisionFor(AccountType.video);
    var subtitle = transform ? null : vttSubtitles[index - 1];
    if (subtitle == null) {
      if (rawSub is LocalSubtitle) {
        subtitle = await loadFileSubtitle(
          path: rawSub.path,
          fileName: PathUtils.subtitleExt,
        );
      } else {
        List<SmartSkipCue> cues;
        try {
          cues = await SmartSkipService.subtitleCues(rawSub);
        } catch (error) {
          if (kDebugMode) debugPrint('subtitle unavailable: $error');
          return;
        }
        if (!isSameSubtitle() || cues.isEmpty) return;
        Future<String> encode(List<SmartSkipCue> lines) =>
            compute<List, String>(SubtitleUtils.json2Vtt, [
              for (final cue in lines)
                {
                  'from': cue.startMs / 1000,
                  'to': (cue.endMs ?? cue.startMs) / 1000,
                  'content': cue.text,
                },
            ]);
        if (transform) {
          bool active() => isSameSubtitle() &&
              videoAccount == Accounts.revisionFor(AccountType.video);
          final result = await LuaMediaText(service).encodeTrack(
            cues, scriptRevision, active, encode,
            resource: LuaContent.has('subtitle') ? await luaMediaResource() : null,
            language: rawSub.lan,
          );
          if (result == null || !active()) return;
          if (result.isEmpty) {
            await plPlayerController.videoPlayerController?.setSubtitleTrack(
              .no(),
            );
            if (active()) vttSubtitlesIndex.value = index;
            return;
          }
          subtitle = (isData: true, id: result);
        } else {
          subtitle = (isData: true, id: await encode(cues));
        }
      }
      if (!isSameSubtitle() || subtitle == null) return;
      if (!transform) vttSubtitles[index - 1] = subtitle;
    }
    if (!isSameSubtitle()) return;
    final subUri = subtitle.isData ? 'memory://${subtitle.id}' : subtitle.id;
    await plPlayerController.videoPlayerController?.setSubtitleTrack(
      SubtitleTrack(subUri, rawSub.lanDoc, rawSub.lan, uri: true),
    );
    if (isSameSubtitle()) vttSubtitlesIndex.value = index;
  }

  // interactive video
  int? graphVersion;
  EdgeInfoData? steinEdgeInfo;
  late final RxBool showSteinEdgeInfo = false.obs;

  Future<void> getSteinEdgeInfo([int? edgeId]) async {
    steinEdgeInfo = null;
    try {
      final res = await Request().get(
        '/x/stein/edgeinfo_v2',
        queryParameters: {
          'bvid': bvid,
          'graph_version': graphVersion,
          'edge_id': ?edgeId,
        },
      );
      if (res.data['code'] == 0) {
        steinEdgeInfo = EdgeInfoData.fromJson(res.data['data']);
      } else {
        if (kDebugMode) {
          debugPrint('getSteinEdgeInfo error: ${res.data['message']}');
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('getSteinEdgeInfo: $e');
    }
  }

  late bool continuePlayingPart = Pref.continuePlayingPart;

  Future<void> _queryPlayInfo() async {
    final generation = _sourceRevision;
    vttSubtitles.clear();
    vttSubtitlesIndex.value = 0;
    if (plPlayerController.showViewPoints) {
      viewPointList.clear();
    }
    final res = await VideoHttp.playInfo(
      bvid: bvid,
      cid: cid.value,
      seasonId: seasonId,
      epId: epId,
    );
    if (!_isCurrentEpisode(generation)) return;
    if (res case Success(:final response)) {
      // interactive video
      if (isUgc && graphVersion == null) {
        try {
          if (ugcIntroCtr.videoDetail.value.rights?.isSteinGate == 1) {
            graphVersion = response.interaction?.graphVersion;
            getSteinEdgeInfo();
          }
        } catch (e) {
          if (kDebugMode) debugPrint('handle stein: $e');
        }
      }

      if (isUgc && continuePlayingPart) {
        continuePlayingPart = false;
        final lastCid = response.lastPlayCid;
        if (lastCid != null && lastCid != 0 && lastCid != cid.value) {
          try {
            final pages = ugcIntroCtr.videoDetail.value.pages;
            if (pages != null && pages.length > 1) {
              final index = pages.indexWhere((item) => item.cid == lastCid);
              if (index != -1) {
                onAddItem(index);
              }
            }
          } catch (_) {}
        }
      }

      if (plPlayerController.showViewPoints &&
          response.viewPoints?.firstOrNull?.type == 2) {
        try {
          final duration = (data.timeLength! / 1000);
          viewPointList.value = response.viewPoints!
              .map((e) => e.toSegment(duration))
              .toList();
        } catch (_) {}
      }

      if (response.subtitle?.subtitles case final sub? when (sub.isNotEmpty)) {
        _setSubtitle(sub);
      } else if (!Accounts.main.isLogin) {
        final res = await DmGrpc.dmView(aid, cid.value);
        if (!_isCurrentEpisode(generation)) return;
        if (res case Success(:final response)) {
          if (DmGrpc.dmViewToSubtitle(response) case final sub?
              when (sub.isNotEmpty)) {
            _setSubtitle(sub);
          }
        } else {
          res.toast();
        }
      }
    }
  }

  Future<void> _setSubtitle(List<Subtitle> sub) async {
    final generation = _sourceRevision;
    subtitles.value = sub;
    final idx = switch (Pref.subtitlePreferenceV2) {
      .off => 0,
      .on => 1,
      .withoutAi => sub.first.lan.startsWith('ai') ? 0 : 1,
      .auto =>
        !sub.first.lan.startsWith('ai') ||
                (PlatformUtils.isMobile &&
                    (await FlutterVolumeController.getVolume() ?? 0.0) <= 0.0)
            ? 1
            : 0,
    };
    if (!_isCurrentEpisode(generation) ||
        !identical(subtitles.firstOrNull, sub.firstOrNull)) {
      return;
    }
    // Metadata may arrive after this route is covered. Remember the track for
    // resume without setting it on the new route's native player.
    if (!playbackSession.active) {
      vttSubtitlesIndex.value = idx;
      return;
    }
    await setSubtitle(idx);
  }

  void updateMediaListHistory(int aid) {
    if (args['sortField'] != null) {
      VideoHttp.medialistHistory(
        desc: _mediaDesc ? 1 : 0,
        oid: aid,
        upperMid: args['mediaId'],
      );
    }
  }

  void makeHeartBeat() {
    if (hasCurrentPlaybackSource &&
        plPlayerController.enableHeart &&
        !plPlayerController.playerStatus.isCompleted &&
        playedTime != null) {
      try {
        plPlayerController.makeHeartBeat(
          data.timeLength != null
              ? (data.timeLength! - playedTime!.inMilliseconds).abs() <= 1000
                    ? -1
                    : playedTime!.inSeconds
              : playedTime!.inSeconds,
          type: HeartBeatType.completed,
          isManual: true,
          aid: aid,
          bvid: bvid,
          cid: cid.value,
          epid: isUgc ? null : epId,
          seasonId: isUgc ? null : seasonId,
          pgcType: isUgc ? null : pgcType,
          videoType: videoType,
        );
      } catch (_) {}
    }
  }

  @override
  void onClose() {
    _playUrlRequest.invalidate();
    _sourceRevision++;
    _localSkipRequest++;
    _bvid.close();
    _aid.close();
    cid.close();
    if (isFileSource) {
      cacheLocalProgress();
    }
    introScrollCtr?.dispose();
    introScrollCtr = null;
    tabCtr.dispose();
    _scrollCtr?.dispose();
    animController
      ?..removeListener(_animListener)
      ..dispose();
    subtitles.clear();
    vttSubtitles.clear();
    super.onClose();
  }

  void onReset({bool isStein = false}) {
    _localSkipRequest++;
    if (isFileSource) {
      cacheLocalProgress();
    }

    _playUrlRequest.invalidate();
    _sourceRevision++;
    args.remove('progress');
    playedTime = null;
    defaultST = null;
    videoUrl = null;
    audioUrl = null;

    // danmaku
    savedDanmaku.value = null;

    // subtitle
    subtitles.clear();
    vttSubtitlesIndex.value = -1;
    vttSubtitles.clear();

    // sponsor block
    postList.clear();
    resetBlock();

    // view point
    if (plPlayerController.showViewPoints) {
      viewPointList.clear();
    }

    // volume
    volume = null;

    if (!isFileSource) {
      // language
      languages.value = null;
      currLang.value = null;

      // dm trend
      if (plPlayerController.showDmChart) {
        dmTrend.value = null;
      }

      // interactive video
      if (!isStein) {
        graphVersion = null;
      }
      steinEdgeInfo = null;
      showSteinEdgeInfo.value = false;
    }
  }

  late final Rx<LoadingState<List<double>>?> dmTrend =
      Rx<LoadingState<List<double>>?>(null);
  late final RxBool showDmTrendChart = true.obs;

  Future<void> _getDmTrend() async {
    final generation = _sourceRevision;
    dmTrend.value = LoadingState<List<double>>.loading();
    try {
      final res = await Request().get(
        'https://bvc.bilivideo.com/pbp/data',
        queryParameters: {
          'aid': aid,
          'bvid': bvid,
          'cid': cid.value,
          'r': 'loader',
        },
      );
      if (!_isCurrentEpisode(generation)) return;
      if (res.data case {'modules': List modules}) {
        for (final module in modules) {
          if (module case {
            'load_mode': 'pbp',
            'params': {'data': Map<String, dynamic> json},
          }) {
            final data = PbpData.fromJson(json);
            if ((data.stepSec ?? 0) > 0 &&
                data.events?.eDefault?.isNotEmpty == true) {
              dmTrend.value = Success(data.events!.eDefault!);
              return;
            }
          }
        }
      }
      dmTrend.value = const Error(null);
    } catch (e) {
      if (!_isCurrentEpisode(generation)) return;
      dmTrend.value = const Error(null);
      if (kDebugMode) debugPrint('_getDmTrend: $e');
    }
  }

  void showNoteList(BuildContext context) {
    String? title;
    try {
      title = ugcIntroCtr.videoDetail.value.title;
    } catch (_) {}
    if (plPlayerController.isFullScreen.value || showVideoSheet) {
      final child = NoteListPage(
        oid: aid,
        enableSlide: false,
        heroTag: heroTag,
        isStein: graphVersion != null,
        title: title,
      );
      PageUtils.showVideoBottomSheet(
        context,
        child: plPlayerController.darkVideoPage
            ? Theme(data: ThemeUtils.darkTheme, child: child)
            : child,
      );
    } else {
      childKey.currentState?.showBottomSheet(
        backgroundColor: Colors.transparent,
        constraints: const BoxConstraints(),
        (context) => NoteListPage(
          oid: aid,
          heroTag: heroTag,
          isStein: graphVersion != null,
          title: title,
        ),
      );
    }
  }

  @pragma('vm:notify-debugger-on-exception')
  bool onSkipSegment() {
    try {
      if (plPlayerController.enableBlock) {
        if (listData.lastOrNull case final SegmentModel item) {
          onSkip(item);
          onRemoveItem(listData.indexOf(item), item);
          return true;
        }
      }
    } catch (e, s) {
      Utils.reportError(e, s);
    }
    return false;
  }

  void toAudioPage() {
    int? id;
    int? extraId;
    PlaylistSource from = PlaylistSource.UP_ARCHIVE;
    if (isPlayAll) {
      id = args['mediaId'];
      extraId = sourceType.extraId;
      from = sourceType.playlistSource!;
    } else if (isUgc) {
      try {
        id = ugcIntroCtr.videoDetail.value.ugcSeason?.id;
        if (id != null) {
          extraId = 8;
          from = PlaylistSource.MEDIA_LIST;
        }
      } catch (_) {}
    }
    // Replace the video route on phones so minimizing audio cannot restart
    // the video that supplied the very same track.
    final transfer = PlatformUtils.isMobile &&
        Uri.tryParse(Get.currentRoute)?.path == '/videoV';
    if (transfer) {
      plPlayerController.pause();
    }
    AudioPage.toAudioPage(
      replaceVideo: transfer,
      initialCover: cover.value,
      itemType: 1,
      id: id,
      oid: aid,
      subId: [cid.value],
      from: from,
      heroTag: _autoPlay.value ? heroTag : null,
      start: playedTime,
      audioUrl: audioUrl,
      extraId: extraId,
    );
  }

  void editPlayUrl() {
    String videoUrl = this.videoUrl ?? '';
    String audioUrl = this.audioUrl ?? '';
    Widget textField({
      required String label,
      required String initialValue,
      required ValueChanged<String> onChanged,
    }) => TextFormField(
      minLines: 1,
      maxLines: 3,
      onChanged: onChanged,
      initialValue: initialValue,
      decoration: InputDecoration(
        label: Text(label),
        border: const OutlineInputBorder(),
      ),
    );
    showGlassDialog(
      context: Get.context!,
      builder: (context) => AlertDialog(
        constraints: Style.dialogFixedConstraints,
        title: Text(context.l10n.playerPlaybackUrl),
        content: Column(
          spacing: 20,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            textField(
              label: 'Video Url',
              initialValue: videoUrl,
              onChanged: (value) => videoUrl = value,
            ),
            textField(
              label: 'Audio Url',
              initialValue: audioUrl,
              onChanged: (value) => audioUrl = value,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Get.back();
              this.videoUrl = videoUrl;
              this.audioUrl = audioUrl;
              playerInit();
            },
            child: Text(context.l10n.commonConfirm),
          ),
        ],
      ),
    );
  }

  @pragma('vm:notify-debugger-on-exception')
  Future<void> onCast() async {
    SmartDialog.showLoading();
    final res = await VideoHttp.tvPlayUrl(
      cid: cid.value,
      objectId: epId ?? aid,
      playurlType: epId != null ? 2 : 1,
      qn: currentVideoQa.value?.code,
    );
    SmartDialog.dismiss();
    if (res case Success(:final response)) {
      final first = response.durl?.firstOrNull;
      if (first == null || first.playUrls.isEmpty) {
        SmartDialog.showToast(Get.context!.l10n.playerCastingNotSupported);
        return;
      }
      final url = VideoUtils.getCdnUrl(first.playUrls);

      String? title;
      try {
        if (isUgc) {
          title = Get.find<UgcIntroController>(
            tag: heroTag,
          ).videoDetail.value.title;
        } else {
          title = Get.find<PgcIntroController>(
            tag: heroTag,
          ).videoDetail.value.title;
        }
      } catch (_) {}
      if (kDebugMode) {
        debugPrint(title);
      }
      if (PlatformUtils.isMobile) {
        final context = Get.context;
        if (context == null || !context.mounted || isClosed) return;
        await showGlassSheet<void>(
          context: context,
          useSafeArea: true,
          isScrollControlled: true,
          builder: (_) => DLNAPage(url: url, title: title),
        );
        return;
      }
      Get.toNamed(
        '/dlna',
        parameters: {
          'url': url,
          'title': ?title,
        },
      );
    } else {
      res.toast();
    }
  }
}
