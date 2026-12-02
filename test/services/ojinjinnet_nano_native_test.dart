import 'dart:io';

import 'package:ex_piliplus/services/ojinjinnet_nano_ort.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bundled runtime performs real int64 tensor inference', () {
    // A 331-byte generated ONNX graph sums masked int64 input rows as float32.
    // Both inputs, dynamic shape, output copying and native disposal are real.
    final session = OjinjinNanoOrtSession(
      File('test/services/fixtures/nano_runtime_probe.onnx'),
    );
    try {
      expect(
        session.logits([
          [101, 2, 102],
          [101, 3, 4, 102],
        ], 999),
        [205.0, 210.0],
      );
      expect(
        session.logits([
          [101, 102],
        ], 0),
        [203.0],
      );
      expect(() => session.logits([], 0), throwsArgumentError);
      expect(
        () => session.logits(List.filled(33, [101, 102]), 0),
        throwsArgumentError,
      );
    } finally {
      session.dispose();
    }
    expect(
      () => session.logits([
        [101, 102],
      ], 0),
      throwsStateError,
    );
    session.dispose();
  }, skip: Platform.isIOS);
}
