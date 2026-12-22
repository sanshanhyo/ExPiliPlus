import 'package:ex_piliplus/models/common/enum_with_label.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:material_ui/material_ui.dart';

enum VisualSpeed with EnumWithLabel {
  half(.5, '0.5×'),
  slower(.75, '0.75×'),
  normal(1, '标准 · 1×'),
  fast(1.25, '1.25×'),
  faster(1.5, '1.5×');

  const VisualSpeed(this.factor, this.label);
  final double factor;
  @override
  final String label;
}

enum GlassTransparency with EnumWithLabel {
  low(.5, '低'),
  standard(1, '标准'),
  high(1.3, '高');

  const GlassTransparency(this.factor, this.label);
  final double factor;
  @override
  final String label;
}

T visualChoice<T>(List<T> values, Object? raw, T fallback) =>
    raw is int && raw >= 0 && raw < values.length ? values[raw] : fallback;

@immutable
class VisualEffects {
  const VisualEffects({
    this.glass = true,
    this.lightweight = false,
    this.reduced = false,
    this.speed = VisualSpeed.normal,
    this.transparency = GlassTransparency.standard,
  });
  final bool glass, lightweight, reduced;
  final VisualSpeed speed;
  final GlassTransparency transparency;
  bool get blur => glass && !lightweight;
  double opacity(double base) => !blur
      ? 1
      : transparency == GlassTransparency.standard
      ? base
      : (1 - (1 - base) * transparency.factor).clamp(.1, 1.0);
  Duration duration(int milliseconds) => reduced
      ? Duration.zero
      : Duration(milliseconds: (milliseconds / speed.factor).round());
  static VisualEffects of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_EffectsScope>()?.effects ??
      const VisualEffects();
  static VisualEffects read(BuildContext? context) =>
      context?.getInheritedWidgetOfExactType<_EffectsScope>()?.effects ??
      const VisualEffects();
}

class _EffectsScope extends InheritedWidget {
  const _EffectsScope(this.effects, {required super.child});
  final VisualEffects effects;
  @override
  bool updateShouldNotify(_EffectsScope oldWidget) =>
      oldWidget.effects.glass != effects.glass ||
      oldWidget.effects.lightweight != effects.lightweight ||
      oldWidget.effects.reduced != effects.reduced ||
      oldWidget.effects.speed != effects.speed ||
      oldWidget.effects.transparency != effects.transparency;
}

/// One settings subscription above the Navigator, including modal routes.
class VisualEffectsHost extends StatefulWidget {
  const VisualEffectsHost({super.key, required this.child});
  final Widget child;
  @override
  State<VisualEffectsHost> createState() => _VisualEffectsHostState();
}

class _VisualEffectsHostState extends State<VisualEffectsHost> {
  static const keys = {
    SettingBoxKey.mobileGlass,
    SettingBoxKey.mobileLowCost,
    SettingBoxKey.mobileReduceMotion,
    SettingBoxKey.mobileMotionSpeed,
    SettingBoxKey.mobileTransparency,
  };
  late final changes = GStorage.setting.watch().where(
    (event) => keys.contains(event.key),
  );
  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: changes,
    builder: (context, _) {
      final box = GStorage.setting;
      final effects = VisualEffects(
        glass: box.get(SettingBoxKey.mobileGlass) != false,
        lightweight: box.get(SettingBoxKey.mobileLowCost) == true,
        reduced:
            box.get(SettingBoxKey.mobileReduceMotion) == true ||
            MediaQuery.disableAnimationsOf(context),
        speed: visualChoice(
          VisualSpeed.values,
          box.get(SettingBoxKey.mobileMotionSpeed),
          VisualSpeed.normal,
        ),
        transparency: visualChoice(
          GlassTransparency.values,
          box.get(SettingBoxKey.mobileTransparency),
          GlassTransparency.standard,
        ),
      );
      return _EffectsScope(
        effects,
        child: MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: effects.reduced),
          child: widget.child,
        ),
      );
    },
  );
}
