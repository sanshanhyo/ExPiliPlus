import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:ex_piliplus/services/ojinjinnet_nano_native.dart';
import 'package:ex_piliplus/services/ojinjinnet_nano_tokenizer.dart';
import 'package:path/path.dart' as path;

/// Runs real downloaded-model inference through the bundled native asset.
/// This intentionally needs no Flutter UI, channel mock, or model in app assets.
Future<void> main(List<String> arguments) async {
  if (arguments.length != 1) {
    stderr.writeln(
      'Usage: dart run tool/ojinjinnet/check_native.dart <model-directory>',
    );
    exitCode = 64;
    return;
  }
  final directory = arguments.single;
  final model = File(path.join(directory, 'model_int8.onnx'));
  final vocab = File(path.join(directory, 'vocab.txt'));
  if (sha256.convert(model.readAsBytesSync()).toString() !=
          '7a40d136af558352492f955b992f34e7618c1e003b259c6b96253d1cda4bd12a' ||
      sha256.convert(vocab.readAsBytesSync()).toString() !=
          '2d6f7e7955612ccba88cbc13b5a20186591c3613cc85667a2cd28be7d4e046ef') {
    throw StateError('Nano model payload checksum mismatch');
  }
  final root = File.fromUri(Platform.script).parent.parent.parent;
  final tokenizerCases = jsonDecode(
    File(path.join(root.path, 'test/ios/ojinjinnet_tokenizer_fixtures.json'))
        .readAsStringSync(),
  ) as List<dynamic>;
  final tokenizer = OjinjinNanoTokenizer(vocab.readAsStringSync());
  for (var index = 0; index < tokenizerCases.length; index++) {
    final fixture = tokenizerCases[index] as Map<String, dynamic>;
    final actual = tokenizer.encode(fixture['text'] as String);
    final expected = (fixture['ids'] as List<dynamic>).cast<int>();
    if (!_equal(actual, expected)) {
      throw StateError('Nano tokenizer differs from reference at case $index');
    }
  }
  final scoreDocument = jsonDecode(
    File(
      path.join(
        root.path,
        'test/services/fixtures/ojinjinnet_nano_scores.json',
      ),
    ).readAsStringSync(),
  ) as Map<String, dynamic>;
  final scoreCases = (scoreDocument['fixtures'] as List<dynamic>)
      .cast<Map<String, dynamic>>();
  final texts = scoreCases.map((fixture) => fixture['text'] as String).toList();
  final scorer = OjinjinNanoNativeScorer(directory);
  var maxDifference = 0.0;
  try {
    final scalar = [
      for (final text in texts) scorer.scores([text]).single,
    ];
    final batched = scorer.scores(texts);
    for (var index = 0; index < scoreCases.length; index++) {
      final expected = (scoreCases[index]['score'] as num).toDouble();
      for (final actual in [scalar[index], batched[index]]) {
        final difference = (actual - expected).abs();
        if (difference > maxDifference) maxDifference = difference;
        if (!actual.isFinite || difference > 0.000001) {
          throw StateError('Nano score differs from reference at case $index');
        }
      }
    }
    final workers = await Future.wait([
      OjinjinNanoNative.scores(directory, texts),
      OjinjinNanoNative.scores(directory, texts.reversed.toList()),
    ]);
    for (var index = 0; index < texts.length; index++) {
      if ((workers[0][index] - batched[index]).abs() > 0.000001 ||
          (workers[1][texts.length - index - 1] - batched[index]).abs() >
              0.000001) {
        throw StateError('Nano worker reordered or changed scores');
      }
    }
  } finally {
    scorer.dispose();
    await OjinjinNanoNative.unload();
  }
  stdout.writeln(
    'Nano inference passed ${tokenizerCases.length} token cases and '
    '${scoreCases.length} scalar/batch/isolate scores. '
    'Maximum reference difference $maxDifference.',
  );
}

bool _equal(List<int> left, List<int> right) {
  if (left.length != right.length) return false;
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) return false;
  }
  return true;
}
