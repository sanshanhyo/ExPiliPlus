import 'dart:typed_data';

import 'package:ex_piliplus/services/qr_image_recognizer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:zxing2/qrcode.dart';

image.Image qrImage(String value) {
  final matrix = Encoder.encode(value, ErrorCorrectionLevel.m).matrix!;
  const scale = 6;
  const margin = 4;
  final result = image.Image(
    width: (matrix.width + margin * 2) * scale,
    height: (matrix.height + margin * 2) * scale,
  );
  image.fill(result, color: image.ColorRgb8(255, 255, 255));
  for (var y = 0; y < matrix.height; y++) {
    for (var x = 0; x < matrix.width; x++) {
      if (matrix.get(x, y) == 1) {
        image.fillRect(
          result,
          x1: (x + margin) * scale,
          y1: (y + margin) * scale,
          x2: (x + margin + 1) * scale - 1,
          y2: (y + margin + 1) * scale - 1,
          color: image.ColorRgb8(0, 0, 0),
        );
      }
    }
  }
  return result;
}

void main() {
  test('recognizes a PNG and returns only its website domain', () {
    final result = recognizeQrImage(
      image.encodePng(qrImage('https://example.org/private?secret=test-value')),
    );
    expect(result.kind, QrContentKind.website);
    expect(result.host, 'example.org');
  });

  test('recognizes a rotated JPEG', () {
    final result = recognizeQrImage(
      image.encodeJpg(
        image.copyRotate(qrImage('https://example.org'), angle: 90),
      ),
    );
    expect(result.host, 'example.org');
  });

  test('recognizes inverted contrast', () {
    final result = recognizeQrImage(
      image.encodePng(image.invert(qrImage('local text'))),
    );
    expect(result.kind, QrContentKind.other);
    expect(result.host, isNull);
  });

  test('Bilibili account domain is classified without exposing payload', () {
    final result = recognizeQrImage(
      image.encodePng(qrImage('https://passport.bilibili.com/example')),
    );
    expect(result.kind, QrContentKind.bilibiliLogin);
    expect(result.host, 'passport.bilibili.com');
  });

  test('lookalike domains and user info cannot impersonate Bilibili', () {
    expect(
      summarizeQrContent('https://passport.bilibili.com.evil.example').kind,
      QrContentKind.website,
    );
    final result = summarizeQrContent(
      'https://passport.bilibili.com@evil.example/?private=hidden',
    );
    expect(result.kind, QrContentKind.website);
    expect(result.host, 'evil.example');
    expect(summarizeQrContent('bilibili://example').host, isNull);
  });

  test('reports an image with no QR code separately from an invalid file', () {
    expect(
      () =>
          recognizeQrImage(image.encodePng(image.Image(width: 64, height: 64))),
      throwsA(
        isA<QrImageException>().having(
          (error) => error.failure,
          'failure',
          QrImageFailure.noQrCode,
        ),
      ),
    );
    expect(
      () => recognizeQrImage(Uint8List.fromList([1, 2, 3])),
      throwsA(
        isA<QrImageException>().having(
          (error) => error.failure,
          'failure',
          QrImageFailure.unsupportedImage,
        ),
      ),
    );
  });

  test('rejects an oversized file before decoding', () {
    expect(
      () => recognizeQrImage(Uint8List(maxQrImageBytes + 1)),
      throwsA(
        isA<QrImageException>().having(
          (error) => error.failure,
          'failure',
          QrImageFailure.imageTooLarge,
        ),
      ),
    );
  });
}
