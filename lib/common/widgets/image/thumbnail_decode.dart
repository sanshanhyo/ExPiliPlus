import 'dart:math' as math;

/// One physical decode axis keeps the source aspect ratio intact. Rounded-up
/// buckets share image-cache entries across nearby desktop window sizes.
/// The full-size gallery uses its own provider and is never downsampled here.
int? thumbnailDecodeExtent({
  required double logicalExtent,
  required double devicePixelRatio,
  required bool byWidth,
  double? sourceAspectRatio,
  bool avatar = false,
}) {
  if (!logicalExtent.isFinite ||
      logicalExtent <= 0 ||
      !devicePixelRatio.isFinite ||
      devicePixelRatio <= 0) {
    return null;
  }
  final maxAxis = avatar ? 512 : 2048;
  final raw = (logicalExtent * devicePixelRatio).clamp(1, maxAxis).ceil();
  final bucket = raw < 128 ? raw : ((raw + 15) ~/ 16) * 16;
  if (sourceAspectRatio == null ||
      !sourceAspectRatio.isFinite ||
      sourceAspectRatio <= 0) {
    return bucket;
  }
  // Long images in square tiles can otherwise decode tens of thousands of
  // invisible rows. Aim for <= 8 MiB RGBA and a 4096px long edge per tile.
  final otherPerAxis = byWidth ? 1 / sourceAspectRatio : sourceAspectRatio;
  final edgeLimit = 4096 / otherPerAxis;
  final pixelLimit = math.sqrt(2097152 / otherPerAxis);
  return math.min(edgeLimit, pixelLimit).clamp(1, bucket).floor();
}
