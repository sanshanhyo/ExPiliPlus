import 'package:ex_piliplus/common/widgets/pair.dart';
import 'package:ex_piliplus/models/common/sponsor_block/segment_model.dart';
import 'package:ex_piliplus/models/common/sponsor_block/segment_type.dart';
import 'package:ex_piliplus/models/common/sponsor_block/skip_type.dart';
import 'package:ex_piliplus/models_new/sponsor_block/segment_item.dart';
import 'package:ex_piliplus/pages/sponsor_block/block_mixin.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

class _Config with BlockConfigMixin {
  _Config(SkipType type)
    : blockSettings = [
        for (final category in SegmentType.values)
          Pair(first: category, second: type),
      ];

  @override
  final enablePgcSkip = false;
  @override
  final enableSponsorBlock = true;
  @override
  final enableBlock = true;
  @override
  final blockLimit = 0;
  @override
  final List<Pair<SegmentType, SkipType>> blockSettings;
  @override
  final blockColor = List<Color>.filled(SegmentType.values.length, Colors.blue);
  @override
  final enableList = {SegmentType.sponsor.name};
}

class _Controller extends GetxController with BlockMixin {
  _Controller(SkipType type) : blockConfig = _Config(type);

  @override
  final BlockConfigMixin blockConfig;
  @override
  bool get isUgc => true;
  @override
  bool get autoPlay => false;
  @override
  bool get preInitPlayer => false;
  @override
  int get timeLength => 60000;
  @override
  int get currPosInMilliseconds => 0;
  @override
  Player? get player => null;
  @override
  Future<void>? seekTo(Duration duration) => null;
}

SegmentItemModel _segment({bool automatic = true}) =>
    SegmentItemModel.fromSmartSkip(
      cid: 42,
      durationMs: 60000,
      startMs: 0,
      endMs: 10000,
      autoEligible: automatic,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'window updates preserve skip-once state and avoid duplicate progress',
    () {
      final controller = _Controller(SkipType.skipOnce);
      addTearDown(controller.onClose);
      controller.handleSBData([_segment()]);
      expect(controller.getFirstSegment(), const Duration(seconds: 10));
      expect(controller.getFirstSegment(), isNull);

      controller.handleSBData([_segment()], replace: true);

      expect(controller.segmentProgressList, hasLength(1));
      expect(controller.getFirstSegment(), isNull);
    },
  );

  test('progressive results preserve an active manual skip prompt', () {
    final controller = _Controller(SkipType.alwaysSkip);
    addTearDown(controller.onClose);
    final segment = _segment(automatic: false);
    controller.handleSBData([segment]);
    final prompt = SegmentModel.fromItemModel(segment, controller.blockConfig);
    expect(prompt.skipType, SkipType.skipManually);
    controller.listData.add(prompt);

    controller.handleSBData([_segment(automatic: false)], replace: true);

    expect(controller.listData, hasLength(1));
    expect(identical(controller.listData.single, prompt), isTrue);
    expect(controller.getFirstSegment(), isNull);
    controller.handleSBData([], replace: true);
    expect(controller.listData, isEmpty);
    expect(controller.segmentProgressList, isEmpty);
  });
}
