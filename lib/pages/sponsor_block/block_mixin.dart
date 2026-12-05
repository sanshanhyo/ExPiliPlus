import 'dart:async' show StreamSubscription, Timer, unawaited;
import 'dart:math' as math;

import 'package:collection/collection.dart';

import 'package:ex_piliplus/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:ex_piliplus/models/common/sponsor_block/segment_model.dart';
import 'package:ex_piliplus/models/common/sponsor_block/segment_type.dart';
import 'package:ex_piliplus/models/common/sponsor_block/skip_type.dart';
import 'package:ex_piliplus/models_new/sponsor_block/segment_item.dart';
import 'package:ex_piliplus/models_new/video/video_play_info/subtitle.dart';
import 'package:ex_piliplus/services/smart_skip/detector.dart';
import 'package:ex_piliplus/services/smart_skip/service.dart';
import 'package:ex_piliplus/utils/duration_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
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
  late final enableSponsorBlock = Pref.enableSponsorBlock;
  late final enableBlock = enableSponsorBlock || enablePgcSkip;
  late final blockColor = Pref.blockColor;
  late final blockLimit = Pref.blockLimit * 1000;
  late final blockSettings = Pref.blockSettings;
  late final enableList = blockSettings
      .where((item) => item.second != SkipType.disable)
      .map((item) => item.first.name)
      .toSet();

  Color _getColor(SegmentType segment) => blockColor[segment.index];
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

  bool get isUgc;
  bool get isFileSource => false;
  late final isBlock = isUgc || !blockConfig.enablePgcSkip;

  int _smartSkipRequest = 0;
  StreamSubscription<Duration>? _smartSkipPositionListener;
  Future<void> Function(int positionMs)? _smartSkipLoader;
  int? _smartSkipWindow;

  void _refreshSmartSkipWindow(Duration position) {
    final window = math.max(0, position.inMilliseconds) ~/ 1800000;
    if (window == _smartSkipWindow || _smartSkipLoader == null) return;
    _smartSkipWindow = window;
    handleSBData([
      for (final item in _segmentList)
        SegmentItemModel(
          category: item.segmentType.name,
          segment: [item.segment.$1, item.segment.$2],
          uuid: item.uuid,
          videoDuration: timeLength,
          source: item.isSmartSkip ? 'biliSmartSkip' : null,
          autoEligible: false,
        ),
    ], replace: true);
    unawaited(_smartSkipLoader!(position.inMilliseconds));
  }

  Future<void> querySmartSkip({
    required int aid,
    required String bvid,
    required int cid,
    required int durationMs,
    String title = '',
    String description = '',
    List<SmartSkipCue> chapters = const [],
    List<Subtitle> subtitles = const [],
    bool metadataLoaded = false,
    bool metadataComplete = true,
  }) async {
    resetBlock();
    final request = _smartSkipRequest;
    var scan = 0;
    final session = SmartSkipSession();
    _smartSkipLoader = (positionMs) async {
      final currentScan = ++scan;
      bool cancelled() =>
          isClosed || request != _smartSkipRequest || currentScan != scan;
      await SmartSkipService.detectVideo(
        aid: aid,
        bvid: bvid,
        cid: cid,
        durationMs: durationMs,
        positionMs: positionMs,
        title: title,
        description: description,
        chapters: chapters,
        subtitles: subtitles,
        session: session,
        metadataLoaded: metadataLoaded,
        metadataComplete: metadataComplete,
        cancelled: cancelled,
        onUpdate: (segments) {
          if (!cancelled()) handleSBData(segments, replace: true);
        },
      );
    };
    _smartSkipWindow = math.max(0, currPosInMilliseconds) ~/ 1800000;
    _smartSkipPositionListener = player?.stream.position.listen(
      _refreshSmartSkipWindow,
    );
    await _smartSkipLoader!(currPosInMilliseconds);
  }

  Future<void> initSkip() async {
    if (isClosed || _segmentList.isEmpty) return;
    cancelBlockListener();
    _blockListener = player?.stream.position.listen(_onPosChanged);
  }

  void _onPosChanged(Duration position) => updateSkipPosition(position);

  void updateSkipPosition(Duration position) {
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
      if (prompt.isSmartSkip && confirmation) _startPromptCountdown(prompt);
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
          first.isSmartSkip &&
          first.requiresConfirmation &&
          first.segment.length <= 5000 &&
          next != null &&
          next.isSmartSkip &&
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
            isSmartSkip: true,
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

  void handleSBData(List<SegmentItemModel> list, {bool replace = false}) {
    if (isClosed) return;
    final duration = list.firstOrNull?.videoDuration ?? timeLength ?? 0;
    final skipped = {
      for (final item in _segmentList)
        if (item.hasSkipped) item.uuid,
    };
    final parsed = <SegmentModel>[];
    if (duration > 0) {
      for (final item in list) {
        if (!blockConfig.enableList.contains(item.category) ||
            item.segment.length != 2 ||
            item.segment[0] < 0 ||
            item.segment[1] < item.segment[0] ||
            item.segment[1] > duration) {
          continue;
        }
        final model = SegmentModel.fromItemModel(
          item,
          isBlock ? blockConfig : null,
        );
        model.hasSkipped = skipped.contains(model.uuid);
        parsed.add(model);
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
        final l10n = Get.context!.l10n;
        videoLabel?.value +=
            '${videoLabel!.value.isNotEmpty ? '/' : ''}'
            '${model.segmentType.localizedTitle(l10n)}';
      }
    }
    if (duration > 0) {
      segmentProgressList.assignAll(
        _segmentList.map(
          (item) => Segment(
            start: (item.segment.$1 / duration).clamp(0.0, 1.0),
            end: (item.segment.$2 / duration).clamp(0.0, 1.0),
            color: blockConfig._getColor(item.segmentType),
          ),
        ),
      );
    }
    if (_blockListener == null && (autoPlay || preInitPlayer)) initSkip();
  }

  void onAddItem(Object item) {
    if (listData.contains(item)) return;
    listData.insert(0, item);
    listKey.currentState?.insertItem(0);
    if (item is SegmentModel && item.isSmartSkip) return;
    _skipTimer ??= Timer.periodic(const Duration(seconds: 4), (_) {
      final legacy = listData.lastWhereOrNull(
        (item) => item is! SegmentModel || !item.isSmartSkip,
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
    if (autoPlay && Pref.blockToast) {
      final l10n = Get.context!.l10n;
      _showBlockToast(
        l10n.sponsorBlockSkipped(
          item.segmentType.localizedShortTitle(l10n),
        ),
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
    if (!valid ||
        item.segment.$2 <= position ||
        (!fromDetail && !item.segment.contains(position))) {
      _removeSkipPrompt(item);
      return;
    }
    final request = ++_skipRequest;
    final mediaRequest = _smartSkipRequest;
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
    final duration = timeLength;
    final destination = item.isSmartSkip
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
    if (destination <= position) return;
    _lastSkip = (destination: destination, settled: false);
    try {
      await seekTo(Duration(milliseconds: destination))
          ?.timeout(const Duration(seconds: 1), onTimeout: () {});
      if (isClosed ||
          request != _skipRequest ||
          mediaRequest != _smartSkipRequest) {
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
          mediaRequest != _smartSkipRequest) {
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

  void showSBDetail() {
    showDialog(
      context: Get.context!,
      builder: (context) => SimpleDialog(
        clipBehavior: .hardEdge,
        contentPadding: const .symmetric(vertical: 10),
        children: _segmentList
            .map(
              (item) => ListTile(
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
                            color: blockConfig._getColor(item.segmentType),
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
                    if (item.segment.$2 != 0)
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
    _smartSkipRequest++;
    _skipRequest++;
    _currentPromptId = null;
    _promptOffered = false;
    _forceManualForVisit = false;
    _attemptedSkipsInVisit.clear();
    _lastSkip = null;
    _skipPrompts = [];
    _smartSkipPositionListener?.cancel();
    _smartSkipPositionListener = null;
    _smartSkipLoader = null;
    _smartSkipWindow = null;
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
    _stopSkipTimer();
    resetBlock();
    super.onClose();
  }
}
