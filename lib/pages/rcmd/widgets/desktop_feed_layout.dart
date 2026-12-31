import 'dart:math' as math;

import 'package:yuri/common/widgets/video_card/desktop_video_thumbnail.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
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
  DesktopFeedLayout._() : super(_effectiveWidth()) {
    StudioLayout.listenable.addListener(reload);
  }

  static final instance = DesktopFeedLayout._();
  static const preferenceKey = StudioProfiles.legacyFeedWidthKey;
  static const spacing = 16.0;

  static double _effectiveWidth() =>
      (StudioLayout.current.size(StudioArea.home) ??
              StudioArea.home.defaultSize)
          .toDouble();

  void reload() => value = _effectiveWidth();

  static DesktopFeedDensity nearestDensity(double value) =>
      DesktopFeedDensity.values.reduce(
        (a, b) =>
            (a.cardWidth - value).abs() <= (b.cardWidth - value).abs() ? a : b,
      );
}

@immutable
class DesktopFeedGeometry {
  DesktopFeedGeometry({
    required double width,
    required double cardWidth,
    required TextScaler textScaler,
    StudioLayout? studio,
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
    final rows = studio?.items(StudioArea.card);
    final size = studio?.size(StudioArea.card);
    itemExtent =
        tileWidth / DesktopVideoThumbnail.ratio +
        (rows == null && size == null
            ? textScaler.scale(90)
            : studioCardDetailsExtent(
                rows ?? StudioArea.card.defaults,
                (size ?? StudioArea.card.defaultSize).toDouble(),
                textScaler,
              ));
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

/// Space for every visible block, including the gap adjacent to the cover.
/// Reserve two title lines even when a particular video uses just one.
double studioCardDetailsExtent(
  List<String> rows,
  double titleSize,
  TextScaler scaler,
) {
  var height = 0.0;
  for (final id in rows) {
    height += switch (id) {
      'title' => 6 + (scaler.scale(titleSize) * 1.35).ceil() * 2.0,
      'author' => 6 + math.max(22.0, (scaler.scale(12) * 1.25).ceil() + 4.0),
      'date' => 6 + (scaler.scale(11) * 1.2).ceilToDouble(),
      'stats' => 6 + math.max(14.0, scaler.scale(11).ceilToDouble()),
      _ when StudioLayout.isScript(id) =>
        10 + (scaler.scale(11) * 1.2).ceilToDouble(),
      _ => 0.0,
    };
  }
  return height;
}
