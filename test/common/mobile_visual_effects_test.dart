import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/utils/settings_import_schema.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mobile defaults preserve the original blur, alpha and timing', () {
    const normal = VisualEffects();
    expect(normal.blur, isTrue);
    expect(normal.opacity(.64), .64);
    expect(normal.duration(340).inMilliseconds, 340);
    expect(
      const VisualEffects(speed: VisualSpeed.faster)
          .duration(300)
          .inMilliseconds,
      200,
    );
    expect(
      const VisualEffects(reduced: true, speed: VisualSpeed.half).duration(300),
      Duration.zero,
    );
  });
  test('solid fallbacks and translucent presets', () {
    for (final effect in [
      const VisualEffects(glass: false),
      const VisualEffects(lightweight: true),
    ]) {
      expect(effect.blur, isFalse);
      expect(effect.opacity(.64), 1);
    }
    expect(
      const VisualEffects(transparency: GlassTransparency.low).opacity(.64),
      greaterThan(.64),
    );
    expect(
      const VisualEffects(transparency: GlassTransparency.high).opacity(.64),
      lessThan(.64),
    );
  });
  test('import validates visual preference values', () {
    SettingsImportSchema.validateSettings({
      SettingBoxKey.mobileGlass: false,
      SettingBoxKey.mobileMotionSpeed: 4,
      SettingBoxKey.mobileTransparency: 2,
    });
    expect(
      () => SettingsImportSchema.validateSettings({
        SettingBoxKey.mobileMotionSpeed: 5,
      }),
      throwsFormatException,
    );
    expect(
      () => SettingsImportSchema.validateSettings({
        SettingBoxKey.mobileTransparency: -1,
      }),
      throwsFormatException,
    );
  });
}
