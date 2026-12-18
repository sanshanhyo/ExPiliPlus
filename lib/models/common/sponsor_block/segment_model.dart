import 'package:ex_piliplus/models/common/sponsor_block/segment_type.dart';
import 'package:ex_piliplus/models/common/sponsor_block/skip_type.dart';
import 'package:ex_piliplus/models_new/sponsor_block/segment_item.dart';
import 'package:ex_piliplus/pages/sponsor_block/block_mixin.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';

class SegmentModel implements Comparable<SegmentModel> {
  SegmentModel({
    required this.uuid,
    required this.segmentType,
    required this.segment,
    required this.skipType,
    this.requiresConfirmation = false,
    this.isLocal = false,
    this.canSeek = true,
    this.server,
    this.members = const [],
  });
  final String uuid;
  final SegmentType segmentType;
  final (int, int) segment;
  final SkipType skipType;
  final bool requiresConfirmation;
  final bool isLocal;
  final bool canSeek;
  final String? server;
  final List<SegmentModel> members;
  bool hasSkipped = false;

  factory SegmentModel.fromItemModel(
    SegmentItemModel model,
    BlockConfigMixin? config,
  ) {
    final segmentType = SegmentType.values.byName(model.category);
    final segment = (model.segment[0], model.segment[1]);
    SkipType skipType;
    if (config != null) {
      final settings = model.isLocal
          ? config.smartSkipSettings
          : config.blockSettings;
      final limit = model.isLocal ? config.smartSkipLimit : config.blockLimit;
      skipType = settings[segmentType.index].second;
      if (skipType != SkipType.disable && skipType != SkipType.showOnly) {
        if (segment.isEq || segment.length < limit) {
          skipType = SkipType.showOnly;
        }
      }
    } else {
      skipType = Pref.pgcSkipType;
    }

    if (model.actionType == 'mute' && skipType != SkipType.disable) {
      skipType = SkipType.showOnly;
    } else if (!model.autoEligible &&
        (skipType == SkipType.alwaysSkip || skipType == SkipType.skipOnce)) {
      skipType = SkipType.skipManually;
    }

    return SegmentModel(
      uuid: model.uuid.isEmpty
          ? '${model.category}:${segment.$1}:${segment.$2}'
          : model.uuid,
      segmentType: segmentType,
      segment: segment,
      skipType: skipType,
      requiresConfirmation: !model.autoEligible,
      isLocal: model.isLocal,
      canSeek: model.actionType != 'mute',
      server: model.server,
    );
  }

  @override
  int compareTo(SegmentModel other) => segment.$1.compareTo(other.segment.$1);
}

extension IntRecordExt on (int, int) {
  bool get isEq => $1 == $2;
  int get length => $2 - $1;
  bool contains(num other) => $1 <= other && other < $2;
}
