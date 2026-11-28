import 'package:ex_piliplus/services/ojinjinnet_nano_model.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter/foundation.dart';

abstract final class AiCommentFilterSettings {
  static const enabledKey = 'aiCommentFilterEnabled';
  static const thresholdKey = 'aiCommentFilterThreshold';
  static const scanRepliesKey = 'aiCommentFilterScanReplies';
  static final ValueNotifier<int> _revision = ValueNotifier(0);

  static ValueListenable<int> get revision => _revision;

  static bool get enabled => GStorage.setting.get(enabledKey) == true;

  static double get threshold {
    final value = GStorage.setting.get(thresholdKey);
    return value is num && value.isFinite && value >= 0 && value <= 1
        ? value.toDouble()
        : 0.5;
  }

  static bool get scanReplies => GStorage.setting.get(scanRepliesKey) != false;

  static Future<void> setEnabled(bool value, {OjinjinNanoModel? model}) async {
    if (value && !(model ?? OjinjinNanoModel.instance).isAvailable) {
      throw StateError('Nano model is not available');
    }
    await GStorage.setting.put(enabledKey, value);
    _revision.value++;
  }

  static Future<void> setThreshold(double value) async {
    if (!value.isFinite || value < 0 || value > 1) {
      throw ArgumentError.value(value, 'value');
    }
    await GStorage.setting.put(thresholdKey, value);
    _revision.value++;
  }

  static Future<void> setScanReplies(bool value) async {
    await GStorage.setting.put(scanRepliesKey, value);
    _revision.value++;
  }
}
