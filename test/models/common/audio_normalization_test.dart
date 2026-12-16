import 'package:ex_piliplus/models/common/audio_normalization.dart';
import 'package:ex_piliplus/models/video/play/url.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final volume = Volume(
    measuredI: -20,
    measuredLra: 5,
    measuredTp: -2,
    measuredThreshold: -30,
    targetOffset: 1,
    targetI: -16,
    targetTp: -1.5,
  );

  test('loudnorm accepts boolean and nonnumeric FFmpeg options', () {
    final result = AudioNormalization.parse(
      volume,
      'loudnorm=I=-16:LRA=11:TP=-1.5:linear=false:print_format=json',
    );
    expect(result, contains('I=-16'));
    expect(result, contains('measured_I=-20'));
    expect(result, contains('linear=false'));
    expect(result, isNot(contains('linear=true')));
    expect(result, contains('print_format=json'));
  });

  test('malformed target options cannot throw during source loading', () {
    for (final input in [
      'loudnorm=I=invalid',
      'loudnorm=I=NaN',
      'loudnorm=I',
    ]) {
      expect(AudioNormalization.parse(volume, input), input);
    }
  });
}
