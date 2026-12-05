import 'dart:async' show StreamSubscription, Timer, unawaited;
import 'dart:math' as math;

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
    unawaited(_smartSkipLoader!(position.inMilliseconds));
  }

  Future<void> querySmartSkip({
    required int aid,
    required String bvid,
    required int cid,
    required int durationMs,
    String description = '',
    List<SmartSkipCue> chapters = const [],
    List<Subtitle> subtitles = const [],
    bool metadataLoaded = false,
  }) async {
    resetBlock();
    final request = _smartSkipRequest;
    var scan = 0;
    final scannedSegments = <int>{};
    final danmakuInput = <SmartSkipCue>[];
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
        description: description,
        chapters: chapters,
        subtitles: subtitles,
        danmaku: danmakuInput,
        scannedDanmakuSegments: scannedSegments,
        metadataLoaded: metadataLoaded,
        cancelled: cancelled,
        onDanmakuSegment: (_, cues) => danmakuInput.addAll(cues),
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

  void _onPosChanged(Duration position) {
    final currentPos = position.inSeconds;
    if (currentPos != _lastBlockPos) {
      _lastBlockPos = currentPos;
      final msPos = position.inMilliseconds;
      for (SegmentModel item in _segmentList) {
        // if (kDebugMode) {
        //   debugPrint(
        //       '${position.inSeconds},,${item.segment.first},,${item.segment.second},,${item.skipType.name},,${item.hasSkipped}');
        // }
        if (msPos >= item.segment.$1 && msPos < item.segment.$2) {
          switch (item.skipType) {
            case SkipType.alwaysSkip:
              onSkip(item);
              break;
            case SkipType.skipOnce:
              if (!item.hasSkipped) {
                item.hasSkipped = true;
                onSkip(item);
              }
              break;
            case SkipType.skipManually:
              if (!item.hasSkipped) {
                item.hasSkipped = true;
                onAddItem(item);
              }
              break;
            default:
              break;
          }
          break;
        } else {
          switch (item.skipType) {
            case .skipManually:
              item.hasSkipped = false;
            default:
          }
        }
      }
    }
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
    if (replace) {
      _clearBlockData(
        preservePrompts: {
          for (final item in parsed)
            if (item.skipType == SkipType.skipManually) item.uuid,
        },
      );
    }
    _segmentList.addAll(parsed);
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
    _skipTimer ??= Timer.periodic(const Duration(seconds: 4), (_) {
      if (listData.isNotEmpty) {
        onRemoveItem(listData.length - 1, listData.last);
      }
    });
  }

  void onRemoveItem(int index, Object item) {
    EasyThrottle.throttle(
      'onRemoveItem',
      const Duration(milliseconds: 500),
      () {
        try {
          listData.removeAt(index);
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

  Future<void> onSkip(SegmentModel item, {bool isSkip = true}) async {
    try {
      await seekTo(Duration(milliseconds: item.segment.$2));
      if (isSkip) {
        _skipToast(item);
      } else {
        final l10n = Get.context!.l10n;
        _showBlockToast(
          l10n.sponsorBlockJumpedTo(
            item.segmentType.localizedShortTitle(l10n),
          ),
        );
      }
    } catch (e) {
      if (kDebugMode) debugPrint('failed to skip: $e');
      if (isSkip) {
        final l10n = Get.context!.l10n;
        _showBlockToast(
          l10n.sponsorBlockSkipFailed(
            item.segmentType.localizedShortTitle(l10n),
          ),
        );
      } else {
        _showBlockToast(Get.context!.l10n.commonJumpFailed);
      }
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
