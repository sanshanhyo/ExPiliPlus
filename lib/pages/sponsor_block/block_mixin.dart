import 'dart:async' show StreamSubscription, Timer, unawaited;
import 'dart:math' as math;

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
import 'package:media_kit/media_kit.dart';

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
          if ((Pref.enableBiliSmartSkip ||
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
  );

  void _listenForFallbackWindows() {
    if (!Pref.enableBiliSmartSkip ||
        _fallbackBvid == null ||
        player == null ||
        !blockMediaReady) {
      return;
    }
    _fallbackPositionListener?.cancel();
    _fallbackPositionListener = player!.stream.position.listen((position) {
      if (!Pref.enableBiliSmartSkip) return;
      final window = position.inMilliseconds ~/ 1800000;
      if (window == _fallbackWindow) return;
      _fallbackWindow = window;
      handleSBData(
        SmartSkipFallback.merge(_communityMarkers, [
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
    if (!Pref.enableBiliSmartSkip || bvid == null || cid == null) {
      return const [];
    }
    final generation = _blockRequestGeneration;
    final scan = ++_localScanGeneration;
    bool cancelled() =>
        isClosed ||
        !Pref.enableBiliSmartSkip ||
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
          !Pref.enableBiliSmartSkip ||
          generation != _blockRequestGeneration ||
          scan != _localScanGeneration) {
        return;
      }
      handleSBData(
        SmartSkipFallback.merge(_communityMarkers, local),
        replace: true,
      );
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
    if (!blockConfig.enableSponsorBlock && !Pref.enableBiliSmartSkip) return;
    final generation = _blockRequestGeneration;
    int? localScan;
    bool cancelled() =>
        isClosed ||
        generation != _blockRequestGeneration ||
        (localScan != null && localScan != _localScanGeneration);
    final result = blockConfig.enableSponsorBlock
        ? await SponsorBlock.getSkipSegments(bvid: bvid, cid: cid)
        : const Success<List<SegmentItemModel>>([]);
    if (cancelled()) return;
    final community = result is Success<List<SegmentItemModel>>
        ? result.response
        : const <SegmentItemModel>[];
    if (!Pref.enableBiliSmartSkip) {
      handleSBData(community, replace: true);
      return;
    }
    if (SmartSkipFallback.hasAdResult(community)) {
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
      localEnabled: () => Pref.enableBiliSmartSkip,
    );
    if (cancelled()) return;
    handleSBData(segments, replace: true);
    _listenForFallbackWindows();
  }

  Future<void> initSkip() async {
    if (isClosed || !blockMediaReady) return;
    _listenForFallbackWindows();
    _updateSegmentProgress();
    if (_segmentList.isEmpty) return;
    cancelBlockListener();
    _blockListener = player?.stream.position.listen(_onPosChanged);
  }

  void _onPosChanged(Duration position) {
    final currentPos = position.inSeconds;
    if (currentPos != _lastBlockPos) {
      _lastBlockPos = currentPos;
      final msPos = position.inMilliseconds;
      for (SegmentModel item in _segmentList) {
        if (item.isLocal && !Pref.enableBiliSmartSkip) continue;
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

  int? get _safeTimeLength {
    try {
      return timeLength;
    } catch (_) {
      return null;
    }
  }

  num? _segmentDurationHint;

  void handleSBData(List<SegmentItemModel> list, {bool replace = false}) {
    if (isClosed) return;
    _watchSmartSkipSetting();
    _receivedSegments = replace
        ? List.of(list)
        : [..._receivedSegments, ...list];
    list = list
        .where(
          (item) => item.isLocal
              ? Pref.enableBiliSmartSkip
              : !isUgc || blockConfig.enableSponsorBlock,
        )
        .toList();
    final skipped = {
      for (final item in _segmentList)
        if (item.hasSkipped) item.uuid,
    };
    if (replace) {
      cancelBlockListener();
      _lastBlockPos = null;
      _segmentList.clear();
      segmentProgressList.clear();
      videoLabel?.value = '';
      final currentIds = list.map((item) => item.uuid).toSet();
      for (var index = listData.length - 1; index >= 0; index--) {
        final item = listData[index];
        if (item is SegmentModel && !currentIds.contains(item.uuid)) {
          listData.removeAt(index);
          listKey.currentState?.removeItem(
            index,
            (context, animation) => buildItem(item, animation),
          );
        }
      }
    }
    for (final item in list) {
      if (!blockConfig.enableList.contains(item.category) ||
          item.segment.length != 2 ||
          item.segment[0] < 0 ||
          item.segment[1] < item.segment[0]) {
        continue;
      }
      final model = SegmentModel.fromItemModel(
        item,
        isBlock ? blockConfig : null,
      );
      model.hasSkipped = skipped.contains(model.uuid);
      _segmentList.add(model);
      _segmentDurationHint = item.videoDuration ?? _segmentDurationHint;
      if (model.segment == const (0, 0)) {
        final label = videoLabel;
        if (label != null) {
          final l10n = Get.context!.l10n;
          label.value +=
              '${label.value.isNotEmpty ? '/' : ''}${model.segmentType.localizedTitle(l10n)}';
        }
      }
    }
    _updateSegmentProgress();
    if (_blockListener == null && (autoPlay || preInitPlayer)) initSkip();
  }

  void _updateSegmentProgress() {
    final currentDuration = _safeTimeLength;
    final duration = currentDuration != null && currentDuration > 0
        ? currentDuration
        : _segmentDurationHint ?? 0;
    if (duration <= 0) return;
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
    if (isBlock && !item.isLocal && Pref.blockTrack) {
      SponsorBlock.viewedVideoSponsorTime(item.uuid, server: item.server);
    }
  }

  Future<void> onSkip(SegmentModel item, {bool isSkip = true}) async {
    if (item.isLocal && !Pref.enableBiliSmartSkip) return;
    if (!item.canSeek) return;
    if (!_segmentList.any(
      (current) => current.uuid == item.uuid && current.segment == item.segment,
    )) {
      return;
    }
    if (item.isLocal && currPosInMilliseconds >= item.segment.$2) return;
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

  void _showVoteDialog(SegmentModel segment) {
    showDialog(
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
    showDialog(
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
    showDialog(
      context: Get.context!,
      builder: (context) => SimpleDialog(
        clipBehavior: .hardEdge,
        contentPadding: const .symmetric(vertical: 10),
        children: _segmentList
            .map(
              (item) => ListTile(
                onTap: () {
                  Get.back();
                  if (isBlock && !item.isLocal) {
                    _showVoteDialog(item);
                  }
                },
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
    cancelBlockListener();
    _lastBlockPos = null;
    videoLabel?.value = '';
    _segmentList.clear();
    segmentProgressList.clear();
  }

  Duration? getFirstSegment([int pos = 0]) {
    for (var i in _segmentList..sort()) {
      if (i.isLocal && !Pref.enableBiliSmartSkip) continue;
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
