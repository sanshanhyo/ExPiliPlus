import 'dart:typed_data';

import 'package:image/image.dart' as image;
import 'package:zxing2/qrcode.dart';

enum QrContentKind { website, bilibiliLogin, other }

/// Only a summary leaves the decoder. QR payloads may contain login secrets.
class QrImageSummary {
  const QrImageSummary(this.kind, {this.host});

  final QrContentKind kind;
  final String? host;
}

enum QrImageFailure { unsupportedImage, imageTooLarge, noQrCode }

class QrImageException implements Exception {
  const QrImageException(this.failure);

  final QrImageFailure failure;
}

const maxQrImageBytes = 20 * 1024 * 1024;
const _maxQrImagePixels = 24 * 1024 * 1024;

QrImageSummary summarizeQrContent(String content) {
  final uri = Uri.tryParse(content.trim());
  if (uri == null ||
      (uri.scheme != 'https' && uri.scheme != 'http') ||
      uri.host.isEmpty) {
    return const QrImageSummary(QrContentKind.other);
  }
  final host = uri.host.toLowerCase();
  if (!RegExp(r'^[a-z0-9.-]+$').hasMatch(host)) {
    return const QrImageSummary(QrContentKind.other);
  }
  return QrImageSummary(
    host == 'passport.bilibili.com' || host == 'passport.biligame.com'
        ? QrContentKind.bilibiliLogin
        : QrContentKind.website,
    host: host,
  );
}

/// Decodes the first image frame locally without retaining the raw payload.
QrImageSummary recognizeQrImage(Uint8List bytes) {
  if (bytes.length > maxQrImageBytes) {
    throw const QrImageException(QrImageFailure.imageTooLarge);
  }
  try {
    final decoder = image.findDecoderForData(bytes);
    final info = decoder?.startDecode(bytes);
    if (info == null || info.width <= 0 || info.height <= 0) {
      throw const QrImageException(QrImageFailure.unsupportedImage);
    }
    if (info.width * info.height > _maxQrImagePixels) {
      throw const QrImageException(QrImageFailure.imageTooLarge);
    }
    final decoded = decoder!.decodeFrame(0);
    if (decoded == null) {
      throw const QrImageException(QrImageFailure.unsupportedImage);
    }
    var pixels = image.bakeOrientation(decoded);
    final longest = pixels.width > pixels.height ? pixels.width : pixels.height;
    if (longest > 2048) {
      pixels = image.copyResize(
        pixels,
        width: pixels.width >= pixels.height ? 2048 : null,
        height: pixels.height > pixels.width ? 2048 : null,
      );
    }
    final rgb = pixels
        .convert(numChannels: 4)
        .getBytes(
          order: image.ChannelOrder.abgr,
        );
    final source = RGBLuminanceSource(
      pixels.width,
      pixels.height,
      rgb.buffer.asInt32List(rgb.offsetInBytes, rgb.lengthInBytes ~/ 4),
    );
    final hints = DecodeHints()..put(DecodeHintType.tryHarder);
    for (final luminance in [source, source.invert()]) {
      try {
        final result = QRCodeReader().decode(
          BinaryBitmap(HybridBinarizer(luminance)),
          hints: hints,
        );
        return summarizeQrContent(result.text);
      } on ReaderException {
        // Try inverted contrast before reporting that no QR code was found.
      }
    }
    throw const QrImageException(QrImageFailure.noQrCode);
  } on QrImageException {
    rethrow;
  } catch (_) {
    // Do not include decoder errors or payloads in logs or user messages.
    throw const QrImageException(QrImageFailure.unsupportedImage);
  }
}
