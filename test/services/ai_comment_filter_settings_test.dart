import 'dart:typed_data';

import 'package:ex_piliplus/services/ai_comment_filter_settings.dart';
import 'package:ex_piliplus/services/ojinjinnet_nano_model.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

class _AvailableModel extends OjinjinNanoModel {
  @override
  bool get isAvailable => true;
}

void main() {
  setUpAll(() async {
    GStorage.setting = await Hive.openBox(
      'ai-comment-settings-test',
      bytes: Uint8List(0),
    );
  });

  setUp(() => GStorage.setting.clear());

  tearDownAll(() => GStorage.setting.close());

  test('defaults require opt-in and use threshold0.5 plus replies', () {
    expect(AiCommentFilterSettings.enabled, isFalse);
    expect(AiCommentFilterSettings.threshold, 0.5);
    expect(AiCommentFilterSettings.scanReplies, isTrue);
  });

  test('enabling requires verified model and persists options', () async {
    await expectLater(
      AiCommentFilterSettings.setEnabled(true),
      throwsStateError,
    );
    expect(AiCommentFilterSettings.enabled, isFalse);
    final available = _AvailableModel();
    addTearDown(available.dispose);
    await AiCommentFilterSettings.setEnabled(true, model: available);
    await AiCommentFilterSettings.setThreshold(0.8);
    await AiCommentFilterSettings.setScanReplies(false);
    expect(AiCommentFilterSettings.enabled, isTrue);
    expect(AiCommentFilterSettings.threshold, 0.8);
    expect(AiCommentFilterSettings.scanReplies, isFalse);
    await AiCommentFilterSettings.setEnabled(false);
    expect(AiCommentFilterSettings.enabled, isFalse);
  });

  test(
    'malformed restored threshold is sanitized and writes are bounded',
    () async {
      for (final value in <Object?>[null, '0.8', double.nan, 2, -1]) {
        await GStorage.setting.put(AiCommentFilterSettings.thresholdKey, value);
        expect(AiCommentFilterSettings.threshold, 0.5);
      }
      await expectLater(
        AiCommentFilterSettings.setThreshold(double.infinity),
        throwsArgumentError,
      );
      expect(AiCommentFilterSettings.threshold, 0.5);
    },
  );
}
