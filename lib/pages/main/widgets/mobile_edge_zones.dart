import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Use view coordinates: nested Scaffolds consume different safe area insets.
abstract final class MobileEdgeZones {
  static const edgeWidth = 24.0;

  static double _split(MediaQueryData media) =>
      media.viewPadding.top +
      (media.size.height - media.viewPadding.vertical) / 3;

  static bool drawerZone(MediaQueryData media, Offset globalPosition) =>
      globalPosition.dy < _split(media);

  /// -1 left, +1 right. Ignore the home indicator and bottom navigation.
  static int wheelSide(MediaQueryData media, Offset globalPosition) {
    if (drawerZone(media, globalPosition) ||
        globalPosition.dy >=
            media.size.height -
                math.max(
                  media.viewPadding.bottom + 64,
                  media.viewInsets.bottom,
                )) {
      return 0;
    }
    if (globalPosition.dx <= media.viewPadding.left + edgeWidth) return -1;
    if (globalPosition.dx >=
        media.size.width - media.viewPadding.right - edgeWidth) {
      return 1;
    }
    return 0;
  }
}
