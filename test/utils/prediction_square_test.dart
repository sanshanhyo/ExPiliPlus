import 'package:ex_piliplus/utils/prediction_square.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('recognizes the confirmed prediction activity on official hosts', () {
    for (final host in ['www.bilibili.com', 'm.bilibili.com', 'bilibili.com']) {
      expect(
        PredictionSquare.isOfficialUrl(
          Uri.parse('https://$host${PredictionSquare.activityPath}?groupId=2'),
        ),
        isTrue,
      );
    }
  });

  test(
    'leaves other activities and lookalike hosts to normal URL handling',
    () {
      for (final url in [
        'https://www.bilibili.com/blackboard/era/other.html',
        'https://www.bilibili.com.example.com${PredictionSquare.activityPath}',
        'https://example.com/${PredictionSquare.activityPath}',
        'bilibili://www.bilibili.com${PredictionSquare.activityPath}',
      ]) {
        expect(PredictionSquare.isOfficialUrl(Uri.parse(url)), isFalse);
      }
    },
  );

  test('preserves prediction share parameters and fragments', () {
    final uri = Uri.parse(
      '${PredictionSquare.url}&topicId=123&x=one%2Btwo&x=two#/detail',
    );
    final parameters = PredictionSquare.webviewParameters(uri);
    expect(parameters['url'], uri.toString());
    expect(parameters.containsKey('uaType'), isFalse);
  });

  test('opens the official prediction square by default', () {
    final parameters = PredictionSquare.webviewParameters();
    expect(parameters['url'], PredictionSquare.url);
    expect(parameters.containsKey('uaType'), isFalse);
  });

  test('keeps the selected question separate from the official share URL', () {
    final uri = Uri.parse('${PredictionSquare.url}?groupId=1#topic');
    const question = 'A "quoted" question?';
    final parameters = PredictionSquare.webviewParameters(uri, question);
    expect(parameters['url'], uri.toString());
    expect(parameters['predictionQuestion'], question);
    expect(
      PredictionSquare.webviewParameters().containsKey('predictionQuestion'),
      isFalse,
    );
  });

  test('preserves the loaded list size for locating later questions', () {
    final parameters = PredictionSquare.webviewParameters(null, 'Later', 80);
    expect(parameters['predictionLoadedCount'], '80');
    expect(parameters['predictionQuestion'], 'Later');
    expect(
      PredictionSquare.webviewParameters().containsKey('predictionLoadedCount'),
      isFalse,
    );
  });
}
