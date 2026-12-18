import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:nativeapi/nativeapi.dart' as native;

/// Copy the picture, not the gallery chrome, current zoom or URL. Resolving
/// the same provider also reuses the displayed frame in Flutter's image cache.
class DesktopImageClipboard {
  const DesktopImageClipboard();

  Future<bool> copy(
    ImageProvider provider,
    ImageConfiguration configuration, {
    required bool Function() isCurrent,
  }) async {
    final stream = provider.resolve(configuration);
    final result = Completer<ImageInfo>();
    final listener = ImageStreamListener(
      (frame, _) {
        if (result.isCompleted) {
          frame.dispose();
        } else {
          result.complete(frame);
        }
      },
      onError: (Object error, StackTrace? stack) {
        if (!result.isCompleted) result.completeError(error, stack);
      },
    );
    stream.addListener(listener);
    try {
      final frame = await result.future.timeout(const Duration(seconds: 15));
      try {
        if (!isCurrent()) return false;
        final png = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (png == null || !isCurrent()) return false;
        return writePng(Uint8List.sublistView(png));
      } finally {
        frame.dispose();
      }
    } finally {
      stream.removeListener(listener);
    }
  }

  @protected
  bool writePng(Uint8List bytes) {
    final image = native.Image.fromBase64(base64Encode(bytes));
    if (image == null) return false;
    try {
      return native.Clipboard.instance.writeImage(image);
    } finally {
      image.dispose();
    }
  }
}
