import 'package:ex_piliplus/services/ojinjinnet_nano_tokenizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final vocabulary = [
    '[PAD]',
    '[UNK]',
    '[CLS]',
    '[SEP]',
    '你',
    '好',
    'cafe',
    'hello',
    '##s',
    ',',
    'ος',
    'οσα',
    'σ',
    '。',
  ];
  final tokenizer = OjinjinNanoTokenizer('${vocabulary.join('\n')}\n');
  List<int> ids(List<String> tokens) => tokens.map(vocabulary.indexOf).toList();

  test('uses Unicode normalization and greedy wordpieces', () {
    expect(
      tokenizer.encode('你好 Café HELLOS,'),
      ids(['[CLS]', '你', '好', 'cafe', 'hello', '##s', ',', '[SEP]']),
    );
    expect(
      tokenizer.encode('ca\u0000fé\u200d'),
      ids(['[CLS]', 'cafe', '[SEP]']),
    );
    expect(tokenizer.encode('unrecognized'), ids(['[CLS]', '[UNK]', '[SEP]']));
  });

  test('matches Python and Swift contextual Greek sigma lowercasing', () {
    expect(
      tokenizer.encode('ΟΣ ΟΣΑ Σ'),
      ids(['[CLS]', 'ος', 'οσα', 'σ', '[SEP]']),
    );
    expect(tokenizer.encode('Ο\u0301Σ。'), ids(['[CLS]', 'ος', '。', '[SEP]']));
  });

  test('retains first 140 and final 50 content tokens', () {
    final encoded = tokenizer.encode('${'你' * 141}${'好' * 51}');
    expect(encoded.length, 192);
    expect(encoded, [2, ...List.filled(140, 4), ...List.filled(50, 5), 3]);
    expect(tokenizer.encode('h' * 101), ids(['[CLS]', '[UNK]', '[SEP]']));
  });
}
