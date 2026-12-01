import 'package:flutter/services.dart';

abstract final class OjinjinNano {
  static const maxBatchSize = 32;
  static const channel = MethodChannel(
    'io.github.sanshanhyo.expiliplus/ojinjinnet_nano',
  );

  static Future<double> score(String text) async {
    if (text.trim().isEmpty) {
      throw ArgumentError.value(null, 'text', 'Comment is empty');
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
        texts.any((text) => text.trim().isEmpty)) {
      throw ArgumentError('Invalid Nano batch');
    }
    final result = await channel.invokeMethod<Object?>('scores', {
      'texts': texts,
    });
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

  static Future<void> unload() => channel.invokeMethod<void>('unload');
}
