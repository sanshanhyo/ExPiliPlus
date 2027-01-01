import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:yuri_runtime/lua_audio.dart';
import 'package:yuri_runtime/lua_compute.dart';
import 'package:yuri_runtime/lua_signal_contract.dart';

void main() {
  test('raw PCM analysis projects bounded output without audio samples', () {
    final silence = analyzeLuaPcm(Uint8List(16000), 1000);
    expect(silence['silent'], isTrue);
    expect(silence['waveform'], hasLength(luaSignalLimits['waveformBuckets']!));
    expect(
      silence['spectrum'],
      hasLength(luaSignalLimits['maxSpectrumBands']!),
    );
    expect(silence['silence'], [
      {'startMs': 1000, 'endMs': 1000 + luaSignalLimits['audioWindowMs']!},
    ]);
    expect(() => analyzeLuaPcm(Uint8List(30), 0), throwsFormatException);
    expect(() => analyzeLuaWave(Uint8List(48), 0), throwsFormatException);
  });

  test('compute operations are portable across headless hosts', () {
    expect(
      (runLuaCompute('compute.stats', {
        'values': [2, 1, 3],
      }) as Map)['median'],
      2,
    );
    expect(
      runLuaCompute('compute.matrix', {
        'left': [
          [3, 4],
        ],
      }),
      [
        [3],
        [4],
      ],
    );
    expect(
      runLuaCompute('compute.similarity', {'left': '完', 'right': '完全'}),
      .5,
    );
    expect(
      (runLuaCompute('compute.time', {'timestamp': 0, 'offsetMinutes': -60})
          as Map)['year'],
      1969,
    );
    expect(
      runLuaCompute('compute.codec', {
        'format': 'csv.decode',
        'value': 'a,"b,c"',
      }),
      [
        ['a', 'b,c'],
      ],
    );
    expect(() => runLuaCompute('not.registered', {}), throwsFormatException);
    expect(() => boundedLuaText('文' * 5500), throwsFormatException);
    expect(() => boundedLuaNumber(double.nan), throwsFormatException);
  });
}
