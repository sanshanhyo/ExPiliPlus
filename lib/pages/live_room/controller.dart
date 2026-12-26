import 'package:ex_piliplus/common/widgets/glass_routes.dart';

import 'dart:async' show Timer, StreamSubscription;
import 'dart:convert' show jsonDecode;
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/dialog/report.dart';
import 'package:ex_piliplus/common/widgets/flutter/text_field/controller.dart';
import 'package:ex_piliplus/http/constants.dart';
import 'package:ex_piliplus/http/live.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/video.dart';
import 'package:ex_piliplus/models/common/super_chat_type.dart';
import 'package:ex_piliplus/models/common/video/base_quality.dart';
import 'package:ex_piliplus/models/model_owner.dart';
import 'package:ex_piliplus/models_new/live/live_danmaku/danmaku_msg.dart';
import 'package:ex_piliplus/models_new/live/live_danmaku/live_emote.dart';
import 'package:ex_piliplus/models_new/live/live_dm_info/data.dart';
import 'package:ex_piliplus/models_new/live/live_info_by_user/medal.dart';
import 'package:ex_piliplus/models_new/live/live_medal_wall/uinfo_medal.dart';
import 'package:ex_piliplus/models_new/live/live_room_info_h5/data.dart';
import 'package:ex_piliplus/models_new/live/live_room_play_info/codec.dart';
import 'package:ex_piliplus/models_new/live/live_room_play_info/stream.dart';
import 'package:ex_piliplus/models_new/live/live_superchat/item.dart';
import 'package:ex_piliplus/models_new/live/live_trace/data.dart';
import 'package:ex_piliplus/pages/common/publish/publish_route.dart';
import 'package:ex_piliplus/pages/danmaku/danmaku_model.dart';
import 'package:ex_piliplus/pages/fans_medal/controller.dart';
import 'package:ex_piliplus/pages/live_room/live_service_timer.dart';
import 'package:ex_piliplus/pages/live_room/send_danmaku/view.dart';
import 'package:ex_piliplus/pages/video/widgets/time_battery_mixin.dart';
import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:ex_piliplus/plugin/pl_player/utils/playback_session.dart';
import 'package:ex_piliplus/plugin/pl_player/models/data_source.dart';
import 'package:ex_piliplus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:ex_piliplus/services/service_locator.dart';
import 'package:ex_piliplus/tcp/live.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/android/bindings.g.dart';
import 'package:ex_piliplus/plugin/pl_player/utils/playback_quality.dart';
import 'package:ex_piliplus/utils/danmaku_utils.dart';
import 'package:ex_piliplus/utils/duration_utils.dart';
import 'package:ex_piliplus/utils/extension/get_ext.dart';
import 'package:ex_piliplus/utils/extension/iterable_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/global_data.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/theme_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:ex_piliplus/utils/video_utils.dart';
import 'package:ex_piliplus/utils/extension/rx_ext.dart';

import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:collection/collection.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/foundation.dart' show kDebugMode, kReleaseMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

part 'package:ex_piliplus/pages/live_room/controller_mixin/block.dart';
part 'package:ex_piliplus/pages/live_room/controller_mixin/data.dart';
part 'package:ex_piliplus/pages/live_room/controller_mixin/dm.dart';
part 'package:ex_piliplus/pages/live_room/controller_mixin/dm_stream.dart';
part 'package:ex_piliplus/pages/live_room/controller_mixin/dm_trim.dart';
part 'package:ex_piliplus/pages/live_room/controller_mixin/like.dart';
part 'package:ex_piliplus/pages/live_room/controller_mixin/medal.dart';
part 'package:ex_piliplus/pages/live_room/controller_mixin/sc.dart';
part 'package:ex_piliplus/pages/live_room/controller_mixin/size.dart';
part 'package:ex_piliplus/pages/live_room/controller_mixin/time.dart';
part 'package:ex_piliplus/pages/live_room/controller_mixin/trace.dart';

const int _kMaxChatCount = 500;
const int _kTrimCount = _kMaxChatCount + 50;
const int _kSafeTrimIndex = 200;

class LiveRoomController extends GetxController
    with
        _LiveDataMixin,
        _LiveSCMixin,
        _LiveTimeMixin,
        _LiveTraceMixin,
        _LiveMedalMixin,
        _LiveBlockMixin,
        _LiveDMMixin,
        _LiveDMTrimMixin,
        _LiveDMStreamMixin,
        _LiveSizeMixin,
        _LiveLikeMixin {
  LiveRoomController(this.heroTag);
  final String heroTag;

  late final playbackSession = PlaybackSession(
    onRevoke: () {
      _stopSizeSub();
      _liveUrlGeneration++;
      _playbackGeneration++;
    },
  );

  int _liveUrlGeneration = 0;
  int _roomInfoGeneration = 0;
  int _playbackGeneration = 0;
  bool _closed = false;

  bool get _isActive => !_closed && !isClosed;

  @override
  int roomId = Get.arguments;
  @override
  final plPlayerController = PlPlayerController.getInstance(isLive: true);

  void startService({bool startDM = true}) {
    _servicesEnabled = true;
    _startLiveTimeTimer();
    _startLiveTraceTimer();
    if (startDM) startLiveMsgStream();
  }

  void stopService({bool stopDM = true}) {
    _servicesEnabled = false;
    _stopLiveTimeTimer();
    _stopLiveTraceTimer();
    if (stopDM) stopLiveMsgStream();
  }

  @override
  void onInit() {
    super.onInit();
    Future.wait(
      [queryLiveUrl(autoFullScreenFlag: true), queryLiveInfoH5()],
    ).whenComplete(_initLiveTraceIfNeeded);
    if (heartbeat.isLogin && !Pref.historyPause) {
      VideoHttp.roomEntryAction(roomId: roomId);
    }
  }

  Future<void>? playerInit({
    bool autoplay = true,
    bool autoFullScreenFlag = false,
  }) {
    if (!_isActive || !playbackSession.active || videoUrl == null) {
      return null;
    }
    final generation = _playbackGeneration;
    return plPlayerController.setDataSource(
      NetworkSource(videoSource: videoUrl!, audioSource: null),
      isCurrent: () =>
          _isActive &&
          playbackSession.active &&
          _playbackGeneration == generation,
      isLive: true,
      autoplay: autoplay,
      isVertical: isPortrait.value,
      autoFullScreenFlag: autoFullScreenFlag,
    );
  }

  Future<void> queryLiveUrl({bool autoFullScreenFlag = false}) async {
    if (!_isActive) return;
    if (!playbackSession.active) return;
    plPlayerController.cancelRetry();
    final generation = ++_liveUrlGeneration;
    _playbackGeneration++;
    bool isCurrent() => _isActive && generation == _liveUrlGeneration;
    if (currentQn.value == null) {
      final quality = await PlaybackQuality.current();
      if (!isCurrent()) return;
      currentQn.value ??= .fromCode(
        quality.live,
      );
    }
    final res = await LiveHttp.liveRoomInfo(
      roomId: roomId,
      qn: currentQn.value!.code,
      onlyAudio: plPlayerController.onlyPlayAudio.value,
    );
    if (!isCurrent()) return;
    if (res case Success(:final response)) {
      if (response.liveStatus != 1) {
        _showDialog(Get.context!.l10n.liveNotStarted);
        return;
      }
      final playurl = response.playurlInfo?.playurl;
      if (playurl == null || playurl.stream.isEmpty) {
        _showDialog(Get.context!.l10n.livePlaybackUrlUnavailable);
        return;
      }

      // uid
      ruid = response.uid;

      // roomId
      if (response.roomId case final roomId?) {
        this.roomId = roomId;
      }

      // live time
      liveTime.value = response.liveTime;
      if (_servicesEnabled) _startLiveTimeTimer();

      isPortrait.value = response.isPortrait ?? false;
      stream = playurl.stream;
      _initStreamIndex();
      await Future.wait([
        ?initLiveUrl(
          streamIndex: streamIndex,
          formatIndex: formatIndex,
          codecIndex: codecIndex,
          liveUrlIndex: liveUrlIndex,
        ),
        if (!isLoaded.value && isMainLogin) _fetchBlockRules(),
      ]);
      if (!isCurrent()) return;
      isLoaded.value = true;
    } else {
      _showDialog(res.toString());
    }
  }

  late List<Stream> stream;
  int streamIndex = 0;
  int formatIndex = 0;
  int codecIndex = 0;
  int liveUrlIndex = 0;

  void _initStreamIndex() {
    // A quality change can remove formats and CDNs from the response.
    streamIndex = formatIndex = codecIndex = 0;
    final pref = Pref.liveStream;
    if (pref != null) {
      try {
        final String protocolName = pref[0];
        final String formatName = pref[1];
        final String codecName = pref[2];
        for (var (i, s) in stream.indexed) {
          if (s.protocolName == protocolName) {
            streamIndex = i;
            for (var (j, f) in s.format.indexed) {
              if (f.formatName == formatName) {
                formatIndex = j;
                for (var (k, c) in f.codec.indexed) {
                  if (c.codecName == codecName) {
                    codecIndex = k;
                    return;
                  }
                }
              }
            }
          }
        }
      } catch (_) {}
    }
  }

  Future<void>? initLiveUrl({
    int streamIndex = 0,
    int formatIndex = 0,
    int codecIndex = 0,
    int liveUrlIndex = 0,
  }) {
    if (!_isActive) return null;
    final generation = ++_playbackGeneration;
    this.streamIndex = streamIndex;
    this.formatIndex = formatIndex;
    this.codecIndex = codecIndex;

    final CodecItem item = stream
        .getOrFirst(streamIndex)
        .format
        .getOrFirst(formatIndex)
        .codec
        .getOrFirst(codecIndex);
    acceptQnList = item.acceptQn;
    // 以服务端返回的码率为准
    currentQn.value = item.currentQn;
    this.liveUrlIndex = liveUrlIndex >= 0 && liveUrlIndex < item.urlInfo.length
        ? liveUrlIndex
        : 0;
    videoUrl = VideoUtils.getLiveCdnUrl(item, index: this.liveUrlIndex);
    return playerInit()?.then((_) {
      if (_isActive &&
          playbackSession.active &&
          generation == _playbackGeneration) {
        _startSizeSub();
      }
    });
  }

  void resumeSizeTracking() {
    if (_isActive && playbackSession.active && isLoaded.value) _startSizeSub();
  }

  Future<void> queryLiveInfoH5() async {
    if (!_isActive) return;
    final generation = ++_roomInfoGeneration;
    final res = await LiveHttp.liveRoomInfoH5(roomId: roomId);
    if (!_isActive || generation != _roomInfoGeneration) return;
    if (res case Success(:final response)) {
      roomInfoH5.value = response;
      title.value = response.roomInfo?.title ?? '';
      watchedShow.value = response.watchedShow?.textLarge;
      if (playbackSession.active) {
        videoPlayerServiceHandler?.onVideoDetailChange(
          response,
          roomId,
          heroTag,
        );
      }
    } else {
      res.toast();
    }
  }

  void _showDialog(String title) {
    if (!playbackSession.active) return;
    showGlassDialog(
      context: Get.context!,
      builder: (_) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(
            onPressed: Get.back,
            child: Text(
              Get.context!.l10n.commonClose,
              style: TextStyle(color: ThemeUtils.theme.colorScheme.outline),
            ),
          ),
          TextButton(
            onPressed: () {
              if (plPlayerController.isDesktopPip) {
                plPlayerController.exitDesktopPip();
              }
              Get
                ..back()
                ..back();
            },
            child: Text(Get.context!.l10n.commonExit),
          ),
        ],
      ),
    );
  }

  @override
  void onClose() {
    _closed = true;
    _liveUrlGeneration++;
    _roomInfoGeneration++;
    _playbackGeneration++;
    stopService();
    super.onClose();
  }

  // 修改画质
  Future<void>? changeQn(LiveQuality qn) {
    if (currentQn.value == qn) {
      return null;
    }
    currentQn.value = qn;
    return queryLiveUrl();
  }

  void toastNotLogin() {
    SmartDialog.showToast(Get.context!.l10n.accountPleaseSignIn);
  }

  void onSendDanmaku([bool fromEmote = false]) {
    if (kReleaseMode && !isMainLogin) {
      toastNotLogin();
      return;
    }
    getUserMedal();
    Get.key.currentState!.push(
      PublishRoute(
        barrierColor: Colors.transparent,
        pageBuilder: (context, animation, secondaryAnimation) {
          return Theme(
            data: ThemeUtils.darkTheme,
            child: LiveSendDmPanel(
              liveRoomController: this,
              items: savedDanmaku,
              autofocus: !fromEmote,
              panelType: fromEmote ? .emoji : .none,
              onSave: (msg) {
                if (msg.isEmpty) {
                  savedDanmaku?.clear();
                  savedDanmaku = null;
                } else {
                  savedDanmaku = msg.toList();
                }
              },
            ),
          );
        },
        transitionDuration: fromEmote
            ? const Duration(milliseconds: 400)
            : PlatformUtils.isDesktop
            ? const Duration(milliseconds: 350)
            : const Duration(milliseconds: 400),
      ),
    );
  }

  final inlineEditor = GlobalKey<LiveSendDmState>();
  final inlineEmotesOpen = false.obs;

  void onAtUser(DanmakuMsg item) {
    final editor = inlineEditor.currentState;
    if (!isFullScreen && editor != null) {
      editor.replyTo(item);
      return;
    }
    savedDanmaku = [
      RichTextItem.fromStart(
        '@${item.name} ',
        rawText: item.extra.mid.toString(),
        type: .at,
        id: item.extra.id.toString(),
      ),
    ];
    onSendDanmaku();
  }

  void reportSC(SuperChatItem item) {
    if (!isMainLogin) {
      toastNotLogin();
      return;
    }
    autoWrapReportDialog(
      Get.context!,
      ReportOptions.liveDanmakuReport,
      withContent: ReportOptions.liveDanmakuReportCheck,
      contentRequired: ReportOptions.liveDanmakuReportCheck,
      (reasonType, reasonDesc, banUid) {
        return LiveHttp.superChatReport(
          id: item.id,
          roomId: roomId,
          uid: item.uid,
          msg: item.message,
          reason: ReportOptions.liveDanmakuReport['']![reasonType]!,
          ts: item.ts,
          token: item.token,
        );
      },
    );
  }

  void toggleDanmaku() {
    final newVal = !plPlayerController.enableShowLiveDanmaku.rawValue;
    plPlayerController.enableShowLiveDanmaku.value = newVal;
    if (!plPlayerController.tempPlayerConf) {
      GStorage.setting.put(
        SettingBoxKey.enableShowLiveDanmaku,
        newVal,
      );
    }
  }
}
