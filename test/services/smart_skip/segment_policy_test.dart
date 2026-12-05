import 'package:ex_piliplus/common/widgets/pair.dart';
import 'package:ex_piliplus/models/common/sponsor_block/segment_model.dart';
import 'package:ex_piliplus/models/common/sponsor_block/segment_type.dart';
import 'package:ex_piliplus/models/common/sponsor_block/skip_type.dart';
import 'package:ex_piliplus/models_new/sponsor_block/segment_item.dart';
import 'package:ex_piliplus/pages/sponsor_block/block_mixin.dart';
import 'package:flutter_test/flutter_test.dart';

class _Config implements BlockConfigMixin {
  _Config(SkipType action)
    : blockSettings = [
        for (final category in SegmentType.values)
          Pair(first: category, second: action),
      ];

  @override
  final List<Pair<SegmentType, SkipType>> blockSettings;

  @override
  final double blockLimit = 0;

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
}
