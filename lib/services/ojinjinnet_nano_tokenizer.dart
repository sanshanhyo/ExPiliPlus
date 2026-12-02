// Dart port of OjinjinNet v1.4.0 WordPieceTokenizer.
// Copyright 2026 LiJiaHua1024. Licensed under Apache-2.0.
// See ios/Runner/OjinjinNanoAssets/LICENSE and NOTICE.

import 'package:unorm_dart/unorm_dart.dart' as unorm;

/// Matches the tokenizer used by the existing iOS scorer and model release.
final class OjinjinNanoTokenizer {
  OjinjinNanoTokenizer(String contents) {
    final lines = contents.split('\n');
    if (lines.last.isEmpty) lines.removeLast();
    for (var index = 0; index < lines.length; index++) {
      final line = lines[index];
      _vocabulary[line.endsWith('\r')
              ? line.substring(0, line.length - 1)
              : line] =
          index;
    }
  }

  final _vocabulary = <String, int>{};
  static final _nonspacingMark = RegExp(r'\p{Mn}', unicode: true);
  static final _control = RegExp(r'[\p{Cc}\p{Cf}]', unicode: true);
  static final _spaceSeparator = RegExp(r'\p{Zs}', unicode: true);
  static final _punctuation = RegExp(r'\p{P}', unicode: true);
  static final _cased = RegExp(r'\p{Cased}', unicode: true);
  static final _caseIgnorable = RegExp(r'\p{Case_Ignorable}', unicode: true);
  int get padId => _vocabulary['[PAD]'] ?? 0;
  int get _unknownId => _vocabulary['[UNK]'] ?? 100;

  List<int> encode(String text) {
    final ids = <int>[];
    final raw = <int>[];
    void flushRaw() {
      if (raw.isEmpty) return;
      ids.addAll(_tokenizeRaw(String.fromCharCodes(raw)));
      raw.clear();
    }

    for (final scalar in text.runes) {
      if (scalar == 0 || scalar == 0xfffd || _isControl(scalar)) {
        continue;
      }
      if (_isWhitespace(scalar)) {
        flushRaw();
      } else if (_isChinese(scalar)) {
        flushRaw();
        ids.add(_vocabulary[String.fromCharCode(scalar)] ?? _unknownId);
      } else {
        raw.add(scalar);
      }
    }
    flushRaw();
    final tokens = ids.length > 190
        ? [...ids.take(140), ...ids.skip(ids.length - 50)]
        : ids;
    return [
      _vocabulary['[CLS]'] ?? 101,
      ...tokens,
      _vocabulary['[SEP]'] ?? 102,
    ];
  }

  List<int> _tokenizeRaw(String text) {
    final ids = <int>[];
    final word = <int>[];
    void flushWord() {
      if (word.isEmpty) return;
      ids.addAll(_wordpiece(word));
      word.clear();
    }

    for (final scalar in unorm.nfd(_lowercase(text)).runes) {
      if (_nonspacingMark.hasMatch(String.fromCharCode(scalar))) continue;
      if (_isPunctuation(scalar)) {
        flushWord();
        ids.addAll(_wordpiece([scalar]));
      } else {
        word.add(scalar);
      }
    }
    flushWord();
    return ids;
  }

  static String _lowercase(String text) {
    if (!text.contains('\u03a3')) return text.toLowerCase();
    // Dart uses simple sigma lowercasing. Python/Swift use Unicode's
    // context-sensitive Final_Sigma rule, which the model tokenizer expects.
    final scalars = text.runes.toList(growable: false);
    final result = StringBuffer();
    for (var index = 0; index < scalars.length; index++) {
      final scalar = scalars[index];
      if (scalar != 0x03a3) {
        result.write(String.fromCharCode(scalar).toLowerCase());
        continue;
      }
      var before = index - 1;
      while (before >= 0 &&
          _caseIgnorable.hasMatch(String.fromCharCode(scalars[before]))) {
        before--;
      }
      var after = index + 1;
      while (after < scalars.length &&
          _caseIgnorable.hasMatch(String.fromCharCode(scalars[after]))) {
        after++;
      }
      final precededByCase =
          before >= 0 && _cased.hasMatch(String.fromCharCode(scalars[before]));
      final followedByCase =
          after < scalars.length &&
          _cased.hasMatch(String.fromCharCode(scalars[after]));
      result.writeCharCode(precededByCase && !followedByCase ? 0x03c2 : 0x03c3);
    }
    return result.toString();
  }

  List<int> _wordpiece(List<int> scalars) {
    if (scalars.length > 100) return [_unknownId];
    final ids = <int>[];
    var start = 0;
    while (start < scalars.length) {
      var end = scalars.length;
      int? match;
      while (start < end) {
        final body = String.fromCharCodes(scalars.sublist(start, end));
        match = _vocabulary[start == 0 ? body : '##$body'];
        if (match != null) break;
        end--;
      }
      if (match == null) return [_unknownId];
      ids.add(match);
      start = end;
    }
    return ids;
  }

  static bool _isControl(int scalar) =>
      scalar != 9 &&
      scalar != 10 &&
      scalar != 13 &&
      _control.hasMatch(String.fromCharCode(scalar));

  static bool _isWhitespace(int scalar) =>
      scalar == 32 ||
      scalar == 9 ||
      scalar == 10 ||
      scalar == 13 ||
      _spaceSeparator.hasMatch(String.fromCharCode(scalar));

  static bool _isPunctuation(int scalar) =>
      (scalar >= 33 && scalar <= 47) ||
      (scalar >= 58 && scalar <= 64) ||
      (scalar >= 91 && scalar <= 96) ||
      (scalar >= 123 && scalar <= 126) ||
      _punctuation.hasMatch(String.fromCharCode(scalar));

  static bool _isChinese(int scalar) =>
      (scalar >= 0x4e00 && scalar <= 0x9fff) ||
      (scalar >= 0x3400 && scalar <= 0x4dbf) ||
      (scalar >= 0x20000 && scalar <= 0x2a6df) ||
      (scalar >= 0x2a700 && scalar <= 0x2b73f) ||
      (scalar >= 0x2b740 && scalar <= 0x2b81f) ||
      (scalar >= 0x2b820 && scalar <= 0x2ceaf) ||
      (scalar >= 0xf900 && scalar <= 0xfaff) ||
      (scalar >= 0x2f800 && scalar <= 0x2fa1f);
}
