import 'package:flutter/services.dart';

abstract final class OjinjinNano {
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
}
