import 'package:ex_piliplus/pages/sponsor_block/mobile_segments.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';

import 'dart:async' show StreamSubscription, Timer, unawaited;
import 'dart:math' as math;

import 'package:collection/collection.dart';

import 'package:ex_piliplus/common/widgets/dialog/simple_dialog_option.dart';
import 'package:ex_piliplus/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/sponsor_block.dart';
import 'package:ex_piliplus/models/common/sponsor_block/segment_model.dart';
import 'package:ex_piliplus/models/common/sponsor_block/segment_type.dart';
import 'package:ex_piliplus/models/common/sponsor_block/skip_type.dart';
import 'package:ex_piliplus/models_new/sponsor_block/segment_item.dart';
import 'package:ex_piliplus/services/smart_skip/fallback.dart';
import 'package:ex_piliplus/services/smart_skip/service.dart';
import 'package:ex_piliplus/utils/duration_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:media_kit/media_kit.dart' hide Subtitle;

mixin BlockConfigMixin {
  late final pgcSkipType = Pref.pgcSkipType;
  late final enablePgcSkip = pgcSkipType != SkipType.disable;
  bool get enableSponsorBlock => Pref.enableSponsorBlock;
  bool get enableBiliSmartSkip => Pref.enableBiliSmartSkip;
  bool get enableBlock =>
      enableSponsorBlock || enableBiliSmartSkip || enablePgcSkip;
  late final blockColor = Pref.blockColor;
  late final blockLimit = Pref.blockLimit * 1000;
  late final blockSettings = Pref.blockSettings;
  late final smartSkipColor = Pref.smartSkipColor;
  late final smartSkipLimit = Pref.smartSkipLimit * 1000;
  late final smartSkipSettings = Pref.smartSkipSettings;
  late final enableList = blockSettings
      .where((item) => item.second != SkipType.disable)
      .map((item) => item.first.name)
      .toSet();

  Color _getColor(SegmentType segment, {bool local = false}) =>
      (local ? smartSkipColor : blockColor)[segment.index];
}

mixin BlockMixin on GetxController {
  int? _lastBlockPos;
  BlockConfigMixin get blockConfig;
  StreamSubscription<Duration>? _blockListener;
  StreamSubscription<Duration>? get blockListener => _blockListener;
  late final List<SegmentModel> _segmentList = <SegmentModel>[];
  late final RxList<Segment> segmentProgressList = <Segment>[].obs;

  Timer? _skipTimer;
  Timer? _smartPromptTimer;
  final _promptClock = Stopwatch();
  int _promptLastTick = 0;
  final _promptRemainingMs = <String, int>{};
  final _hoveredPrompts = <String>{};
  final promptCountdown = <String, int>{}.obs;
  List<SegmentModel> _skipPrompts = [];
  String? _currentPromptId;
  bool _promptOffered = false;
  bool _forceManualForVisit = false;
  final _attemptedSkipsInVisit = <String>{};
  ({int destination, bool settled})? _lastSkip;
  int _skipRequest = 0;

  bool get isPlayingForSkip => player?.state.playing ?? false;
  int get skipPromptElapsedMs => _promptClock.elapsedMilliseconds;
  late final listKey = GlobalKey<AnimatedListState>();
  late final List<Object> listData = [];

  RxString? get videoLabel => null;
  Player? get player;
  bool get autoPlay;
  int? get timeLength;
  bool get preInitPlayer;
  int get currPosInMilliseconds;
  bool get isFullScreen => false;
  bool get blockMediaReady => true;

  bool get isUgc;
  bool get isFileSource => false;
  late final isBlock = isUgc || !blockConfig.enablePgcSkip;

  int _blockRequestGeneration = 0;
  int _localScanGeneration = 0;
  String? _fallbackBvid;
  int? _fallbackCid;
  int? _fallbackWindow;
  SmartSkipSession _fallbackSession = SmartSkipSession();
  List<SegmentItemModel> _communityMarkers = const [];
  List<SegmentItemModel> _localSegments = const [];
  StreamSubscription<Duration>? _fallbackPositionListener;
  StreamSubscription<dynamic>? _smartSkipSettingListener;
  String? _queryBvid;
  int? _queryCid;
  List<SegmentItemModel> _receivedSegments = const [];

  void _watchSmartSkipSetting() {
    _smartSkipSettingListener ??= GStorage.setting
        .watch()
        .where(
          (event) =>
              event.key == SettingBoxKey.enableBiliSmartSkip ||
              event.key == SettingBoxKey.enableSponsorBlock,
        )
        .listen((event) {
          _localScanGeneration++;
          _fallbackPositionListener?.cancel();
          _fallbackPositionListener = null;
          _fallbackSession = SmartSkipSession();
          _localSegments = const [];
          final bvid = _queryBvid;
          final cid = _queryCid;
          final received = List<SegmentItemModel>.of(_receivedSegments);
          if ((blockConfig.enableBiliSmartSkip ||
                  event.key == SettingBoxKey.enableSponsorBlock) &&
              bvid != null &&
              cid != null) {
            unawaited(querySponsorBlock(bvid: bvid, cid: cid));
          }
          handleSBData(received, replace: true);
        });
  }

  Future<List<SegmentItemModel>> detectLocalSponsorSegments({
    required String bvid,
    required int cid,
    required int positionMs,
    required bool Function() cancelled,
  }) => SmartSkipService.detectFallback(
    bvid: bvid,
    cid: cid,
    positionMs: positionMs,
    session: _fallbackSession,
    cancelled: cancelled,
    playbackDurationMs: () => _readyDurationMs,
    onUpdate: (local) {
      if (cancelled()) return;
      _localSegments = local;
      handleSBData(_mergeWithCommunity(local), replace: true);
    },
  );

  List<SegmentItemModel> _mergeWithCommunity(List<SegmentItemModel> local) =>
      SmartSkipFallback.merge(
        _communityMarkers,
        local,
        enabledCommunityCategories: blockConfig.enableList,
      );

  void _listenForFallbackWindows() {
    if (!blockConfig.enableBiliSmartSkip ||
        _fallbackBvid == null ||
        player == null ||
        !blockMediaReady) {
      return;
    }
    _fallbackPositionListener?.cancel();
    _fallbackPositionListener = player!.stream.position.listen((position) {
      if (!blockConfig.enableBiliSmartSkip) return;
      final window = position.inMilliseconds ~/ 1800000;
      if (window == _fallbackWindow) return;
      _fallbackWindow = window;
      handleSBData(
        _mergeWithCommunity([
          for (final item in _localSegments)
            SegmentItemModel.fromNormalizedJson(item.toJson())
              ..autoEligible = false,
        ]),
        replace: true,
      );
      unawaited(_refreshLocalFallback(position.inMilliseconds));
    });
  }

  Future<List<SegmentItemModel>> _loadLocalFallback(int positionMs) async {
    final bvid = _fallbackBvid;
    final cid = _fallbackCid;
    if (!blockConfig.enableBiliSmartSkip || bvid == null || cid == null) {
      return const [];
    }
    final generation = _blockRequestGeneration;
    final scan = ++_localScanGeneration;
    bool cancelled() =>
        isClosed ||
        !blockConfig.enableBiliSmartSkip ||
        generation != _blockRequestGeneration ||
        scan != _localScanGeneration;
    final local = await detectLocalSponsorSegments(
      bvid: bvid,
      cid: cid,
      positionMs: positionMs,
      cancelled: cancelled,
    );
    if (cancelled()) return const [];
    _localSegments = local;
    return local;
  }

  Future<void> _refreshLocalFallback(int positionMs) async {
    final generation = _blockRequestGeneration;
    final scan = _localScanGeneration + 1;
    try {
      final local = await _loadLocalFallback(positionMs);
      if (isClosed ||
          !blockConfig.enableBiliSmartSkip ||
          generation != _blockRequestGeneration ||
          scan != _localScanGeneration) {
        return;
      }
      handleSBData(_mergeWithCommunity(local), replace: true);
    } catch (error) {
      if (kDebugMode) debugPrint('local skip fallback unavailable: $error');
    }
  }

  Future<void> querySponsorBlock({
    required String bvid,
    required int cid,
  }) async {
    resetBlock();
    if (!isUgc || isFileSource) return;
    _watchSmartSkipSetting();
    _queryBvid = bvid;
    _queryCid = cid;
    if (!blockConfig.enableSponsorBlock && !blockConfig.enableBiliSmartSkip) {
      return;
    }
    final generation = _blockRequestGeneration;
    int? localScan;
    bool cancelled() =>
        isClosed ||
        generation != _blockRequestGeneration ||
        (localScan != null && localScan != _localScanGeneration);
    final result = blockConfig.enableSponsorBlock
        ? await SponsorBlock.getSkipSegments(
            bvid: bvid,
            cid: cid,
            durationMs: _readyDurationMs,
          )
        : const Success<List<SegmentItemModel>>([]);
    if (cancelled()) return;
    final community = result is Success<List<SegmentItemModel>>
        ? result.response
        : const <SegmentItemModel>[];
    if (!blockConfig.enableBiliSmartSkip) {
      handleSBData(community, replace: true);
      return;
    }
    if (SmartSkipFallback.hasAdResult(
      community,
      enabledCommunityCategories: blockConfig.enableList,
    )) {
      handleSBData(community, replace: true);
      return;
    }
    _communityMarkers = community;
    _fallbackBvid = bvid;
    _fallbackCid = cid;
    _fallbackWindow = blockMediaReady ? currPosInMilliseconds ~/ 1800000 : 0;
    if (community.isNotEmpty) handleSBData(community, replace: true);
    _listenForFallbackWindows();
    final segments = await SmartSkipFallback.resolve(
      mirror: result,
      detectLocal: () {
        localScan = _localScanGeneration + 1;
        return _loadLocalFallback(blockMediaReady ? currPosInMilliseconds : 0);
      },
      cancelled: cancelled,
      localEnabled: () => blockConfig.enableBiliSmartSkip,
      enabledCommunityCategories: blockConfig.enableList,
    );
    if (cancelled()) return;
    handleSBData(segments, replace: true);
    _listenForFallbackWindows();
  }

  Future<void> initSkip() async {
    if (isClosed || !blockMediaReady) return;
    _listenForFallbackWindows();
    if (_fallbackSession.waitingForMediaDuration && _readyDurationMs != null) {
      unawaited(_refreshLocalFallback(currPosInMilliseconds));
    }
    _updateSegmentProgress();
    if (_segmentList.isEmpty) return;
    cancelBlockListener();
    _blockListener = player?.stream.position.listen(_onPosChanged);
  }

  void _onPosChanged(Duration position) => updateSkipPosition(position);

  void updateSkipPosition(Duration position) {
    if (!blockMediaReady) return;
    final msPos = position.inMilliseconds;
    if (msPos == _lastBlockPos) return;
    _lastBlockPos = msPos;
    final active = _segmentList.firstWhereOrNull(
      (item) => item.segment.contains(msPos),
    );
    final prompt = _skipPrompts.firstWhereOrNull(
      (item) => item.segment.contains(msPos),
    );
    final cameBack =
        prompt != null &&
        _lastSkip?.settled == true &&
        msPos < _lastSkip!.destination - 1000;
    if (_currentPromptId != prompt?.uuid || cameBack) {
      final changed = _currentPromptId != prompt?.uuid;
      _removeDisplayedSkipPrompts();
      _currentPromptId = prompt?.uuid;
      _promptOffered = false;
      _forceManualForVisit = cameBack;
      _lastSkip = null;
      if (changed) _attemptedSkipsInVisit.clear();
    }
    if (prompt == null) return;
    final confirmation =
        active?.requiresConfirmation ?? prompt.requiresConfirmation;
    final automatic =
        active != null &&
        !confirmation &&
        !_forceManualForVisit &&
        (active.skipType == SkipType.alwaysSkip ||
            (active.skipType == SkipType.skipOnce && !active.hasSkipped));
    if (automatic && _attemptedSkipsInVisit.add(active.uuid)) {
      unawaited(onSkip(active));
      return;
    }
    if (!confirmation && _promptRemainingMs.containsKey(prompt.uuid)) {
      _clearPromptCountdown(prompt.uuid);
    }
    if (!_promptOffered) {
      _promptOffered = true;
      onAddItem(prompt);
      if (prompt.isLocal && confirmation) _startPromptCountdown(prompt);
    }
  }

  static List<SegmentModel> _groupSkipPrompts(List<SegmentModel> segments) {
    final enabled =
        segments
            .where(
              (item) =>
                  item.skipType != SkipType.disable &&
                  item.skipType != SkipType.showOnly,
            )
            .toList()
          ..sort();
    final prompts = <SegmentModel>[];
    for (var index = 0; index < enabled.length; index++) {
      final first = enabled[index];
      final next = index + 1 < enabled.length ? enabled[index + 1] : null;
      final related =
          first.isLocal &&
          first.requiresConfirmation &&
          first.segment.length <= 5000 &&
          next != null &&
          next.isLocal &&
          !next.requiresConfirmation &&
          next.segment.$1 >= first.segment.$2 &&
          next.segment.$1 - first.segment.$2 <= 5000;
      if (related) {
        prompts.add(
          SegmentModel(
            uuid: '${first.uuid}+${next.uuid}',
            segmentType: first.segmentType,
            segment: (first.segment.$1, next.segment.$2),
            skipType: SkipType.skipManually,
            requiresConfirmation: true,
            isLocal: true,
            members: [first, next],
          ),
        );
        index++;
      } else {
        prompts.add(first);
      }
    }
    return prompts;
  }

  int? get _safeTimeLength {
    try {
      return timeLength;
    } catch (_) {
      return null;
    }
  }

  int? get _readyDurationMs {
    if (!blockMediaReady) return null;
    final duration = _safeTimeLength;
    return duration != null && duration > 0 ? duration : null;
  }

  num? _segmentDurationHint;

  bool _isSourceEnabled(SegmentModel item) => item.isLocal
      ? blockConfig.enableBiliSmartSkip
      : !isUgc || blockConfig.enableSponsorBlock;

  void handleSBData(List<SegmentItemModel> list, {bool replace = false}) {
    if (isClosed) return;
    _watchSmartSkipSetting();
    _receivedSegments = replace
        ? List.of(list)
        : [..._receivedSegments, ...list];
    final duration = _readyDurationMs;
    final skipped = {
      for (final item in _segmentList)
        if (item.hasSkipped) item.uuid,
    };
    final parsed = <SegmentModel>[];
    if (replace) _segmentDurationHint = null;
    for (final item in list) {
      if (item.segment.length != 2 ||
          item.segment[0] < 0 ||
          item.segment[1] < item.segment[0] ||
          (duration != null && item.segment[1] > duration) ||
          !SegmentType.values.any((type) => type.name == item.category)) {
        continue;
      }
      final model = SegmentModel.fromItemModel(
        item,
        isBlock ? blockConfig : null,
      );
      if (!_isSourceEnabled(model) || model.skipType == SkipType.disable) {
        continue;
      }
      model.hasSkipped = skipped.contains(model.uuid);
      parsed.add(model);
      final hint = item.videoDuration;
      if (hint != null && hint > 0) {
        _segmentDurationHint = math.max(_segmentDurationHint ?? 0, hint);
      }
    }
    final prompts = _groupSkipPrompts(
      replace ? parsed : [..._segmentList, ...parsed],
    );
    if (replace) {
      _clearBlockData(preservePrompts: {for (final item in prompts) item.uuid});
    }
    _segmentList.addAll(parsed);
    _skipPrompts = prompts;
    for (final model in parsed) {
      if (model.segment == const (0, 0)) {
        final label = videoLabel;
        final l10n = Get.context?.l10n;
        if (label != null && l10n != null) {
          label.value +=
              '${label.value.isNotEmpty ? '/' : ''}'
              '${model.segmentType.localizedTitle(l10n)}';
        }
      }
    }
    _updateSegmentProgress();
    if (_blockListener == null && (autoPlay || preInitPlayer)) initSkip();
  }

  void _updateSegmentProgress() {
    final duration = _readyDurationMs ?? _segmentDurationHint ?? 0;
    if (duration <= 0) return;
    segmentProgressList.assignAll(
      _segmentList
          .where((item) => item.segment.$2 <= duration)
          .map(
            (item) => Segment(
              start: (item.segment.$1 / duration).clamp(0.0, 1.0),
              end: (item.segment.$2 / duration).clamp(0.0, 1.0),
              color: blockConfig._getColor(
                item.segmentType,
                local: item.isLocal,
              ),
            ),
          ),
    );
  }

  void onAddItem(Object item) {
    if (listData.contains(item)) return;
    listData.insert(0, item);
    listKey.currentState?.insertItem(0);
    if (item is SegmentModel && item.isLocal) return;
    _skipTimer ??= Timer.periodic(const Duration(seconds: 4), (_) {
      final legacy = listData.lastWhereOrNull(
        (item) => item is! SegmentModel || !item.isLocal,
      );
      if (legacy != null) onRemoveItem(listData.indexOf(legacy), legacy);
    });
  }

  void _startPromptCountdown(SegmentModel item) {
    _promptRemainingMs[item.uuid] = 5000;
    promptCountdown[item.uuid] = 5;
    if (_smartPromptTimer != null) return;
    _promptClock.start();
    _promptLastTick = skipPromptElapsedMs;
    _smartPromptTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      _tickSkipPrompts();
    });
  }

  void _tickSkipPrompts() {
    final now = skipPromptElapsedMs;
    final elapsed = now - _promptLastTick;
    _promptLastTick = now;
    if (!isPlayingForSkip) return;
    for (final uuid in _promptRemainingMs.keys.toList()) {
      if (_hoveredPrompts.contains(uuid)) continue;
      final remaining = math.max(0, _promptRemainingMs[uuid]! - elapsed);
      _promptRemainingMs[uuid] = remaining;
      promptCountdown[uuid] = (remaining / 1000).ceil();
      if (remaining == 0) {
        final item = listData.firstWhereOrNull(
          (item) => item is SegmentModel && item.uuid == uuid,
        );
        if (item != null) _removeSkipPrompt(item);
      }
    }
  }

  void setSkipPromptHovered(SegmentModel item, bool hovered) {
    _tickSkipPrompts();
    if (hovered) {
      _hoveredPrompts.add(item.uuid);
    } else {
      _hoveredPrompts.remove(item.uuid);
    }
  }

  void _clearPromptCountdown(String uuid) {
    _promptRemainingMs.remove(uuid);
    _hoveredPrompts.remove(uuid);
    promptCountdown.remove(uuid);
    if (_promptRemainingMs.isEmpty) {
      _smartPromptTimer?.cancel();
      _smartPromptTimer = null;
      _promptClock.stop();
    }
  }

  void _removeSkipPrompt(Object item) {
    final index = listData.indexOf(item);
    if (index < 0) return;
    listData.removeAt(index);
    if (item is SegmentModel) _clearPromptCountdown(item.uuid);
    listKey.currentState?.removeItem(
      index,
      (context, animation) => buildItem(item, animation),
    );
  }

  void _removeDisplayedSkipPrompts() {
    for (final item in listData.whereType<SegmentModel>().toList()) {
      _removeSkipPrompt(item);
    }
  }

  void onRemoveItem(int index, Object item) {
    EasyThrottle.throttle(
      'onRemoveItem',
      const Duration(milliseconds: 500),
      () {
        try {
          if (index < 0 ||
              index >= listData.length ||
              !identical(listData[index], item)) {
            return;
          }
          listData.removeAt(index);
          if (item is SegmentModel) _clearPromptCountdown(item.uuid);
          if (listData.isEmpty) {
            _stopSkipTimer();
          }
          listKey.currentState?.removeItem(
            index,
            (context, animation) => buildItem(item, animation),
          );
        } catch (_) {}
      },
    );
  }

  Widget buildItem(Object item, Animation<double> animation) =>
      throw UnimplementedError();

  void _stopSkipTimer() {
    if (_skipTimer != null) {
      _skipTimer!.cancel();
      _skipTimer = null;
    }
  }

  Future<void>? seekTo(Duration duration);

  void _skipToast(SegmentModel item) {
    if (autoPlay && (item.isLocal ? Pref.smartSkipToast : Pref.blockToast)) {
      final l10n = Get.context!.l10n;
      _showBlockToast(
        l10n.sponsorBlockSkipped(
          item.segmentType.localizedShortTitle(l10n),
        ),
      );
    }
    if (isUgc &&
        !item.isLocal &&
        blockConfig.enableSponsorBlock &&
        Pref.blockTrack) {
      unawaited(
        SponsorBlock.viewedVideoSponsorTime(item.uuid, server: item.server),
      );
    }
  }

  Future<void> onSkip(
    SegmentModel item, {
    bool isSkip = true,
    bool fromDetail = false,
  }) async {
    final position = currPosInMilliseconds;
    final current = item.members.isEmpty ? [item] : item.members;
    final valid = current.every(
      (member) => _segmentList.any(
        (entry) => entry.uuid == member.uuid && entry.segment == member.segment,
      ),
    );
    final duration = _safeTimeLength;
    if (!valid ||
        !blockMediaReady ||
        !_isSourceEnabled(item) ||
        !item.canSeek ||
        (duration != null && duration > 0 && item.segment.$2 > duration) ||
        (!fromDetail && !item.segment.contains(position))) {
      _removeSkipPrompt(item);
      return;
    }
    final request = ++_skipRequest;
    final mediaRequest = _blockRequestGeneration;
    for (final member in current) {
      member.hasSkipped = true;
      for (final entry in _segmentList.where(
        (entry) => entry.uuid == member.uuid,
      )) {
        entry.hasSkipped = true;
      }
    }
    _promptOffered = true;
    _removeDisplayedSkipPrompts();
    final destination = item.isLocal
        ? math.max(
            position,
            math.min(
              item.segment.$2 + 50,
              duration != null && duration > 300
                  ? duration - 300
                  : item.segment.$2,
            ),
          )
        : item.segment.$2;
    if (destination == position || (!fromDetail && destination < position)) {
      return;
    }
    _lastSkip = (destination: destination, settled: false);
    try {
      await seekTo(Duration(milliseconds: destination))
          ?.timeout(const Duration(seconds: 1), onTimeout: () {});
      if (isClosed ||
          request != _skipRequest ||
          mediaRequest != _blockRequestGeneration) {
        return;
      }
      _lastSkip = (destination: destination, settled: true);
      // Native seeks preserve playback state, including a pause made while seeking.
      if (isSkip) {
        _skipToast(item);
      } else {
        final l10n = Get.context!.l10n;
        _showBlockToast(
          l10n.sponsorBlockJumpedTo(item.segmentType.localizedShortTitle(l10n)),
        );
      }
    } catch (error) {
      if (isClosed ||
          request != _skipRequest ||
          mediaRequest != _blockRequestGeneration) {
        return;
      }
      _lastSkip = (destination: destination, settled: true);
      if (kDebugMode) debugPrint('failed to skip: $error');
      _lastBlockPos = null;
    }
  }

  void _showBlockToast(String msg) {
    SmartDialog.showToast(
      msg,
      alignment: isFullScreen ? const Alignment(0, 0.7) : null,
    );
  }

  void _showVoteDialog(SegmentModel segment) {
    showGlassDialog(
      context: Get.context!,
      builder: (context) => SimpleDialog(
        clipBehavior: .hardEdge,
        contentPadding: const .symmetric(vertical: 10),
        children: [
          DialogOption(
            child: Text(
              context.l10n.sponsorBlockUpvote,
              style: const TextStyle(fontSize: 14),
            ),
            onPressed: () {
              Get.back();
              _doVote(segment, 1);
            },
          ),
          DialogOption(
            child: Text(
              context.l10n.sponsorBlockDownvote,
              style: const TextStyle(fontSize: 14),
            ),
            onPressed: () {
              Get.back();
              _doVote(segment, 0);
            },
          ),
          DialogOption(
            child: Text(
              context.l10n.sponsorBlockChangeCategory,
              style: const TextStyle(fontSize: 14),
            ),
            onPressed: () {
              Get.back();
              _showCategoryDialog(segment);
            },
          ),
        ],
      ),
    );
  }

  void _doVote(SegmentModel segment, int type) =>
      SponsorBlock.voteOnSponsorTime(
        uuid: segment.uuid,
        type: type,
        server: segment.server,
      ).then(
        (i) => SmartDialog.showToast(
          i.isSuccess
              ? Get.context!.l10n.sponsorBlockVoteSucceeded
              : Get.context!.l10n.sponsorBlockVoteFailed(i.toString()),
        ),
      );

  void _showCategoryDialog(SegmentModel segment) {
    showGlassDialog(
      context: Get.context!,
      builder: (context) => SimpleDialog(
        clipBehavior: .hardEdge,
        contentPadding: const .symmetric(vertical: 10),
        children: SegmentType.values
            .map(
              (item) => ListTile(
                dense: true,
                onTap: () {
                  final l10n = context.l10n;
                  Get.back();
                  SponsorBlock.voteOnSponsorTime(
                    uuid: segment.uuid,
                    category: item,
                    server: segment.server,
                  ).then((i) {
                    SmartDialog.showToast(
                      i.isSuccess
                          ? l10n.sponsorBlockCategoryChangeSucceeded
                          : l10n.sponsorBlockCategoryChangeFailed(
                              i.toString(),
                            ),
                    );
                  });
                },
                title: Text.rich(
                  TextSpan(
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Container(
                          height: 10,
                          width: 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: blockConfig._getColor(item),
                          ),
                        ),
                        style: const TextStyle(fontSize: 14, height: 1),
                      ),
                      TextSpan(
                        text: ' ${item.localizedTitle(context.l10n)}',
                        style: const TextStyle(fontSize: 14, height: 1),
                      ),
                    ],
                  ),
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  void showSBDetail() {
    if (PlatformUtils.isMobile) {
      final generation = _blockRequestGeneration;
      final items = _segmentList.toList()..sort();
      showGlassSheet<void>(
        context: Get.context!,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => MobileSegmentSheet(
          durationMs: (_readyDurationMs ?? _segmentDurationHint ?? 0).round(),
          entries: items,
          color: (item) =>
              blockConfig._getColor(item.segmentType, local: item.isLocal),
          onSeek: (item) {
            if (isClosed ||
                generation != _blockRequestGeneration ||
                !blockMediaReady ||
                !_segmentList.contains(item) ||
                !item.canSeek) {
              return;
            }
            seekTo(Duration(milliseconds: item.segment.$1));
          },
          onSkip: (item) {
            if (!isClosed && generation == _blockRequestGeneration) {
              onSkip(item, fromDetail: true);
            }
          },
          onVote: isUgc && blockConfig.enableSponsorBlock
              ? (item) {
                  if (!isClosed && generation == _blockRequestGeneration) {
                    _showVoteDialog(item);
                  }
                }
              : null,
        ),
      );
      return;
    }
    showGlassDialog(
      context: Get.context!,
      builder: (context) => SimpleDialog(
        clipBehavior: .hardEdge,
        contentPadding: const .symmetric(vertical: 10),
        children: _segmentList
            .map(
              (item) => ListTile(
                onTap: isUgc && !item.isLocal && blockConfig.enableSponsorBlock
                    ? () {
                        Get.back();
                        _showVoteDialog(item);
                      }
                    : null,
                dense: true,
                title: Text.rich(
                  TextSpan(
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Container(
                          height: 10,
                          width: 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: blockConfig._getColor(
                              item.segmentType,
                              local: item.isLocal,
                            ),
                          ),
                        ),
                        style: const TextStyle(fontSize: 14, height: 1),
                      ),
                      TextSpan(
                        text:
                            ' ${item.segmentType.localizedTitle(context.l10n)}',
                        style: const TextStyle(fontSize: 14, height: 1),
                      ),
                    ],
                  ),
                ),
                contentPadding: const EdgeInsets.only(left: 16, right: 8),
                subtitle: Text(
                  context.l10n.sponsorBlockSegmentRange(
                    DurationUtils.formatDuration(item.segment.$1 / 1000),
                    DurationUtils.formatDuration(item.segment.$2 / 1000),
                  ),
                  style: const TextStyle(fontSize: 13),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.skipType.localizedLabel(context.l10n),
                      style: const TextStyle(fontSize: 13),
                    ),
                    if (item.segment.$2 != 0 && item.canSeek)
                      SizedBox(
                        width: 36,
                        height: 36,
                        child: IconButton(
                          tooltip: item.skipType == SkipType.showOnly
                              ? context.l10n.sponsorBlockJumpToSegment
                              : context.l10n.sponsorBlockSkipSegment,
                          onPressed: () {
                            Get.back();
                            onSkip(
                              item,
                              isSkip: item.skipType != SkipType.showOnly,
                              fromDetail: true,
                            );
                          },
                          style: IconButton.styleFrom(
                            padding: EdgeInsets.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: Icon(
                            item.skipType == SkipType.showOnly
                                ? Icons.my_location
                                : MdiIcons.debugStepOver,
                            size: 18,
                            color: ColorScheme.of(
                              context,
                            ).onSurface.withValues(alpha: 0.7),
                          ),
                        ),
                      )
                    else
                      const SizedBox(width: 10),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  void cancelBlockListener() {
    if (_blockListener != null) {
      _blockListener!.cancel();
      _blockListener = null;
    }
  }

  void resetBlock() {
    _blockRequestGeneration++;
    _skipRequest++;
    _currentPromptId = null;
    _promptOffered = false;
    _forceManualForVisit = false;
    _attemptedSkipsInVisit.clear();
    _lastSkip = null;
    _skipPrompts = [];
    _localScanGeneration++;
    _fallbackPositionListener?.cancel();
    _fallbackPositionListener = null;
    _fallbackBvid = null;
    _fallbackCid = null;
    _fallbackWindow = null;
    _queryBvid = null;
    _queryCid = null;
    _receivedSegments = const [];
    _communityMarkers = const [];
    _localSegments = const [];
    _fallbackSession = SmartSkipSession();
    _segmentDurationHint = null;
    _clearBlockData();
  }

  void _clearBlockData({Set<String> preservePrompts = const {}}) {
    cancelBlockListener();
    for (var index = listData.length - 1; index >= 0; index--) {
      final item = listData[index];
      if (item is SegmentModel && !preservePrompts.contains(item.uuid)) {
        listData.removeAt(index);
        _clearPromptCountdown(item.uuid);
        listKey.currentState?.removeItem(
          index,
          (context, animation) => buildItem(item, animation),
        );
      }
    }
    if (listData.isEmpty) _stopSkipTimer();
    _lastBlockPos = null;
    videoLabel?.value = '';
    _segmentList.clear();
    segmentProgressList.clear();
  }

  Duration? getFirstSegment([int pos = 0]) {
    for (var i in _segmentList..sort()) {
      if (!_isSourceEnabled(i) || !i.canSeek) continue;
      final (start, end) = i.segment;
      if (start == end) {
        continue;
      } else if (start - pos < 100) {
        if (switch (i.skipType) {
          .alwaysSkip => true,
          .skipOnce => !i.hasSkipped,
          _ => false,
        }) {
          _skipToast(i);
          i.hasSkipped = true;
          pos = math.max(pos, i.segment.$2);
        }
      } else {
        break;
      }
    }
    if (pos != 0) {
      return Duration(milliseconds: pos);
    }
    return null;
  }

  @override
  void onClose() {
    _smartSkipSettingListener?.cancel();
    _stopSkipTimer();
    resetBlock();
    super.onClose();
  }
}
