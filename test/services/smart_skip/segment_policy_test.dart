import 'package:ex_piliplus/common/widgets/pair.dart';
import 'package:ex_piliplus/models/common/sponsor_block/segment_model.dart';
import 'package:ex_piliplus/models/common/sponsor_block/segment_type.dart';
import 'package:ex_piliplus/models/common/sponsor_block/skip_type.dart';
import 'package:ex_piliplus/models_new/sponsor_block/segment_item.dart';
import 'package:ex_piliplus/pages/sponsor_block/block_mixin.dart';
import 'package:flutter_test/flutter_test.dart';

class _Config implements BlockConfigMixin {
  _Config(SkipType action, {SkipType? localAction})
    : blockSettings = [
        for (final category in SegmentType.values)
          Pair(first: category, second: action),
      ],
      smartSkipSettings = [
        for (final category in SegmentType.values)
          Pair(first: category, second: localAction ?? action),
      ];

  @override
  final List<Pair<SegmentType, SkipType>> blockSettings;
  @override
  final List<Pair<SegmentType, SkipType>> smartSkipSettings;

  @override
  final double blockLimit = 0;
  @override
  final double smartSkipLimit = 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final action in SkipType.values) {
    test('uncertain evidence preserves $action or requires confirmation', () {
      final segment = SegmentItemModel.fromSmartSkip(
        cid: 1,
        durationMs: 120000,
        startMs: 10000,
        endMs: 20000,
        autoEligible: false,
      );
      final model = SegmentModel.fromItemModel(segment, _Config(action));
      expect(
        model.skipType,
        action == SkipType.alwaysSkip || action == SkipType.skipOnce
            ? SkipType.skipManually
            : action,
      );
    });
  }

  test('corroborated evidence follows user automatic skip preference', () {
    final segment = SegmentItemModel.fromSmartSkip(
      cid: 1,
      durationMs: 120000,
      startMs: 10000,
      endMs: 20000,
      autoEligible: true,
    );
    expect(
      SegmentModel.fromItemModel(
        segment,
        _Config(SkipType.alwaysSkip),
      ).skipType,
      SkipType.alwaysSkip,
    );
  });

  test('community and local segments use separate skip policies', () {
    final config = _Config(SkipType.alwaysSkip, localAction: SkipType.disable);
    final local = SegmentItemModel.fromSmartSkip(
      cid: 1,
      durationMs: 120000,
      startMs: 10000,
      endMs: 20000,
      autoEligible: true,
    );
    final community = SegmentItemModel(
      category: SegmentType.sponsor.name,
      segment: local.segment,
      uuid: 'community',
    );

    expect(
      SegmentModel.fromItemModel(local, config).skipType,
      SkipType.disable,
    );
    expect(
      SegmentModel.fromItemModel(community, config).skipType,
      SkipType.alwaysSkip,
    );
  });
}
