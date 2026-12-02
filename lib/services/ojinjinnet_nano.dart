import 'dart:convert';

import 'package:ex_piliplus/services/ojinjinnet_nano_native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

abstract final class OjinjinNano {
  static const maxBatchSize = 32;
  static const directoryName = 'ojinjinnet-nano-v1.4.0';
  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform != TargetPlatform.fuchsia;
  static const channel = MethodChannel(
    'io.github.sanshanhyo.expiliplus/ojinjinnet_nano',
  );

  static Future<double> score(String text) async {
    if (text.trim().isEmpty || utf8.encode(text).length > 131072) {
      throw ArgumentError.value(null, 'text', 'Comment is empty');
    }
    if (defaultTargetPlatform != TargetPlatform.iOS) {
      return (await scores([text])).single;
    }
    final result = await channel.invokeMethod<Object?>('score', {'text': text});
    if (result is! num || !result.isFinite || result < 0 || result > 1) {
      throw const FormatException('Invalid Nano score');
    }
    return result.toDouble();
  }

  static Future<List<double>> scores(List<String> texts) async {
    if (texts.isEmpty) return const [];
    if (texts.length > maxBatchSize ||
        texts.any(
          (text) => text.trim().isEmpty || utf8.encode(text).length > 131072,
        )) {
      throw ArgumentError('Invalid Nano batch');
    }
    final Object? result;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      result = await channel.invokeMethod<Object?>('scores', {'texts': texts});
    } else {
      final directory = path.join(
        (await getApplicationSupportDirectory()).path,
        'models',
        directoryName,
      );
      result = await OjinjinNanoNative.scores(directory, texts);
    }
    if (result is! List || result.length != texts.length) {
      throw const FormatException('Invalid Nano batch scores');
    }
    return result
        .map((value) {
          if (value is! num || !value.isFinite || value < 0 || value > 1) {
            throw const FormatException('Invalid Nano score');
          }
          return value.toDouble();
        })
        .toList(growable: false);
  }

  static Future<void> unload() => defaultTargetPlatform == TargetPlatform.iOS
      ? channel.invokeMethod<void>('unload')
      : OjinjinNanoNative.unload();
}
