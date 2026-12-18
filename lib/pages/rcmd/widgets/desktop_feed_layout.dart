import 'dart:math' as math;

import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

enum DesktopFeedDensity {
  comfortable(320, '宽松', 'Comfortable'),
  standard(270, '标准', 'Standard'),
  compact(230, '紧凑', 'Compact'),
  dense(190, '高密度', 'Dense');

  const DesktopFeedDensity(
    this.cardWidth,
    this.chineseLabel,
    this.englishLabel,
  );

  final double cardWidth;
  final String chineseLabel;
  final String englishLabel;

  String label(BuildContext context) =>
      Localizations.localeOf(context).languageCode == 'zh'
      ? chineseLabel
      : englishLabel;
}

/// Desktop density is separate from the mobile card width preference.
class DesktopFeedLayout extends ValueNotifier<double> {
  DesktopFeedLayout._() : super(_readWidth());

  static final instance = DesktopFeedLayout._();
  static const preferenceKey = 'desktopRecommendCardWidth';
  static const spacing = 16.0;

  static double _readWidth() {
    final saved = GStorage.setting.get(preferenceKey);
    return saved is num && saved >= 150 && saved <= 500
        ? saved.toDouble()
        : Pref.recommendCardWidth;
  }

  void reload() => value = _readWidth();

  DesktopFeedDensity get density => nearestDensity(value);

  static DesktopFeedDensity nearestDensity(double value) =>
      DesktopFeedDensity.values.reduce(
        (a, b) =>
            (a.cardWidth - value).abs() <= (b.cardWidth - value).abs() ? a : b,
      );

  void select(DesktopFeedDensity density) {
    value = density.cardWidth;
    GStorage.setting.put(preferenceKey, value);
  }

  Future<void> restoreDefault() async {
    await GStorage.setting.delete(preferenceKey);
    value = _readWidth();
  }
}

@immutable
class DesktopFeedGeometry {
  DesktopFeedGeometry({
    required double width,
    required double cardWidth,
    required TextScaler textScaler,
  }) : columns = math.max(
         1,
         ((width + DesktopFeedLayout.spacing) /
                 (cardWidth + DesktopFeedLayout.spacing))
             .ceil(),
       ) {
    final tileWidth = math.max(
      0.0,
      (width - DesktopFeedLayout.spacing * (columns - 1)) / columns,
    );
    itemExtent = tileWidth / Style.aspectRatio16x9 + textScaler.scale(90);
  }

  final int columns;
  late final double itemExtent;

  double get _rowStride => itemExtent + DesktopFeedLayout.spacing;

  int firstItemAt(double offset) =>
      math.max(0, (offset / _rowStride).floor()) * columns;

  double offsetForItem(
    int index, {
    required DesktopFeedGeometry previousGeometry,
    required double previousOffset,
  }) {
    final previousStride = previousGeometry._rowStride;
    final rowFraction = (previousOffset % previousStride) / previousStride;
    return (index ~/ columns + rowFraction) * _rowStride;
  }
}
