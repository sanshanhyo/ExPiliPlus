// ignore_for_file: overridden_fields

import 'dart:async';

import 'package:ex_piliplus/common/widgets/pair.dart';
import 'package:ex_piliplus/models/common/sponsor_block/segment_model.dart';
import 'package:ex_piliplus/models/common/sponsor_block/segment_type.dart';
import 'package:ex_piliplus/models/common/sponsor_block/skip_type.dart';
import 'package:ex_piliplus/models_new/sponsor_block/segment_item.dart';
import 'package:ex_piliplus/pages/sponsor_block/block_mixin.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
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
  final enableSponsorBlock = false;
  @override
  final enableBiliSmartSkip = true;
  @override
  final enableBlock = true;
  @override
  final double blockLimit = 0;
  @override
  double get smartSkipLimit => blockLimit;
  @override
  final List<Pair<SegmentType, SkipType>> blockSettings;
  @override
  List<Pair<SegmentType, SkipType>> get smartSkipSettings => blockSettings;
  @override
  final blockColor = List<Color>.filled(SegmentType.values.length, Colors.blue);
  @override
  List<Color> get smartSkipColor => blockColor;
}

class _SettingsBox implements Box<dynamic> {
  @override
  Stream<BoxEvent> watch({dynamic key}) => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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
  int positionMs = 0;
  bool playing = false;
  int clockMs = 0;
  Completer<void>? pendingSeek;
  final seeks = <Duration>[];

  @override
  int get currPosInMilliseconds => positionMs;
  @override
  bool get isPlayingForSkip => playing;
  @override
  int get skipPromptElapsedMs => clockMs;
  @override
  Player? get player => null;
  @override
  Future<void> seekTo(Duration duration) {
    seeks.add(duration);
    if (pendingSeek != null) return pendingSeek!.future;
    positionMs = duration.inMilliseconds;
    return Future.value();
  }

  void moveTo(int position) {
    positionMs = position;
    updateSkipPosition(Duration(milliseconds: position));
  }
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

  setUpAll(() => GStorage.setting = _SettingsBox());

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

  test('stale skip prompts cannot jump backwards after a user seek', () async {
    final controller = _Controller(SkipType.skipManually);
    addTearDown(controller.onClose);
    controller.handleSBData([_segment()]);
    controller.moveTo(1000);
    final prompt = controller.listData.single as SegmentModel;
    controller.positionMs = 20000;

    await controller.onSkip(prompt);

    expect(controller.seeks, isEmpty);
    expect(controller.listData, isEmpty);
  });

  test(
    'a pending seek is attempted once and a same-interval return is manual',
    () async {
      final controller = _Controller(SkipType.alwaysSkip);
      addTearDown(controller.onClose);
      controller.pendingSeek = Completer<void>();
      controller.handleSBData([_segment()]);
      controller.moveTo(1000);
      controller.moveTo(1500);
      expect(controller.seeks, hasLength(1));
      controller.pendingSeek!.complete();
      await Future<void>.delayed(Duration.zero);
      controller.moveTo(2000);
      expect(controller.seeks, hasLength(1));
      expect(controller.listData, hasLength(1));
    },
  );

  test('skip once offers a manual prompt on later visits', () async {
    final controller = _Controller(SkipType.skipOnce);
    addTearDown(controller.onClose);
    controller.handleSBData([_segment()]);
    controller.moveTo(1000);
    await Future<void>.delayed(Duration.zero);
    controller.moveTo(20000);
    controller.moveTo(1000);
    expect(controller.seeks, hasLength(1));
    expect(controller.listData, hasLength(1));
  });

  test(
    'explicit always-skip preference applies again after leaving the interval',
    () async {
      final controller = _Controller(SkipType.alwaysSkip);
      addTearDown(controller.onClose);
      controller.handleSBData([_segment()]);
      controller.moveTo(1000);
      await Future<void>.delayed(Duration.zero);
      controller.moveTo(20000);
      controller.moveTo(1000);
      expect(controller.seeks, hasLength(2));
    },
  );

  test(
    'nearby uncertain introduction and trusted break share one manual prompt',
    () {
      final controller = _Controller(SkipType.skipManually);
      addTearDown(controller.onClose);
      controller.handleSBData([
        SegmentItemModel.fromSmartSkip(
          cid: 42,
          durationMs: 60000,
          startMs: 0,
          endMs: 3000,
          autoEligible: false,
        ),
        SegmentItemModel.fromSmartSkip(
          cid: 42,
          durationMs: 60000,
          startMs: 5000,
          endMs: 20000,
          autoEligible: true,
        ),
      ]);
      controller.moveTo(1000);
      final prompt = controller.listData.single as SegmentModel;
      expect(prompt.segment, (0, 20000));
      expect(prompt.members, hasLength(2));
      expect(controller.promptCountdown[prompt.uuid], 5);
      controller.moveTo(6000);
      expect(controller.listData.single, same(prompt));
      expect(controller.promptCountdown, isEmpty);
    },
  );

  testWidgets(
    'uncertain prompt countdown pauses with playback and pointer hover',
    (tester) async {
      final controller = _Controller(SkipType.skipManually);
      addTearDown(controller.onClose);
      controller.handleSBData([_segment(automatic: false)]);
      controller.moveTo(1000);
      final prompt = controller.listData.single as SegmentModel;
      controller.clockMs = 6000;
      await tester.pump(const Duration(milliseconds: 250));
      expect(controller.promptCountdown[prompt.uuid], 5);
      controller.playing = true;
      controller.clockMs = 7000;
      await tester.pump(const Duration(milliseconds: 250));
      expect(controller.promptCountdown[prompt.uuid], 4);
      controller.setSkipPromptHovered(prompt, true);
      controller.clockMs = 17000;
      await tester.pump(const Duration(milliseconds: 250));
      expect(controller.promptCountdown[prompt.uuid], 4);
      controller.setSkipPromptHovered(prompt, false);
      controller.clockMs = 21000;
      await tester.pump(const Duration(milliseconds: 250));
      expect(controller.listData, isEmpty);
      controller.moveTo(1100);
      expect(controller.listData, isEmpty);
      controller.moveTo(20000);
      controller.moveTo(1000);
      expect(controller.listData, hasLength(1));
      controller.onClose();
      await tester.pump(const Duration(milliseconds: 250));
    },
  );
}
