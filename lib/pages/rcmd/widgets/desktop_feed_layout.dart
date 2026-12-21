import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/video_card/desktop_video_thumbnail.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

enum DesktopFeedDensity {
  comfortable(320),
  standard(270),
  compact(230),
  dense(190);

  const DesktopFeedDensity(this.cardWidth);

  final double cardWidth;

  String label(BuildContext context) => switch (this) {
    .comfortable => context.l10n.desktopFeedComfortable,
    .standard => context.l10n.commonStandard,
    .compact => context.l10n.desktopFeedCompact,
    .dense => context.l10n.desktopFeedDense,
  };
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
         math.min(
           ((width + DesktopFeedLayout.spacing) /
                   (150 + DesktopFeedLayout.spacing))
               .floor(),
           ((width + DesktopFeedLayout.spacing) /
                   (cardWidth + DesktopFeedLayout.spacing))
               .ceil(),
         ),
       ) {
    final tileWidth = math.max(
      0.0,
      (width - DesktopFeedLayout.spacing * (columns - 1)) / columns,
    );
    itemExtent = tileWidth / DesktopVideoThumbnail.ratio + textScaler.scale(90);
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
