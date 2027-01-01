part of 'lua_media.dart';

// Flutter color conversion and the host's grapheme segmentation stay here.
Object _compute(String method, Map<String, Object?> args) {
  switch (method) {
    case 'compute.text':
      final text = boundedLuaText(args['text']);
      final find = args['find'];
      return {
        'codepoints': text.runes.length,
        'characters': text.characters.length,
        'upper': text.toUpperCase(),
        'lower': text.toLowerCase(),
        'trim': text.trim(),
        'compact': text.trim().replaceAll(RegExp(r'\s+'), ' '),
        if (find != null) 'contains': text.contains(boundedLuaText(find)),
      };
    case 'compute.color':
      final hex = boundedLuaText(args['hex']);
      if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) invalidLuaArgument();
      final color = ui.Color(
        0xff000000 | int.parse(hex.substring(1), radix: 16),
      );
      final hsl = HSLColor.fromColor(color);
      return {
        'r': (color.r * 255).round(),
        'g': (color.g * 255).round(),
        'b': (color.b * 255).round(),
        'h': hsl.hue,
        's': hsl.saturation,
        'l': hsl.lightness,
        'luminance': color.computeLuminance(),
      };
    default:
      return runLuaCompute(method, args);
  }
}
