import 'package:ex_piliplus/common/widgets/image/thumbnail_decode.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'thumbnail decode follows physical pixels, with bounded resize buckets',
    () {
      int? width(double value, double dpr, {bool avatar = false}) =>
          thumbnailDecodeExtent(
            logicalExtent: value,
            devicePixelRatio: dpr,
            byWidth: true,
            avatar: avatar,
          );
      expect(width(30, 2, avatar: true), 60);
      expect(width(888, 3, avatar: true), 512);
      expect(width(200, 2), 400);
      expect(width(201, 2), width(207, 2));
      expect(width(2000, 2), 2048);
      expect(width(double.infinity, 2), isNull);
      expect(width(double.nan, 2), isNull);
      expect(width(0, 2), isNull);
    },
  );

  test('panoramic and tall feed images have a bounded long edge', () {
    for (final byWidth in [true, false]) {
      final size = thumbnailDecodeExtent(
        logicalExtent: 440,
        devicePixelRatio: 2,
        byWidth: byWidth,
        sourceAspectRatio: byWidth ? 1 / 32 : 32,
      );
      expect(size, 128);
      expect(
        thumbnailDecodeExtent(
          logicalExtent: 2000,
          devicePixelRatio: 2,
          byWidth: byWidth,
          sourceAspectRatio: 1,
        ),
        1448,
      );
    }
  });
}
