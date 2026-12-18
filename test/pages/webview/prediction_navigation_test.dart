import 'package:ex_piliplus/pages/webview/prediction_navigation.dart';
import 'package:ex_piliplus/utils/prediction_square.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('hands an official activity App link to the external confirmation', () {
    expect(
      isPredictionAppNavigation(
        current: Uri.parse('${PredictionSquare.url}?groupId=1#topic'),
        destination: Uri.parse('bilibili://browser/?url=public-activity'),
      ),
      isTrue,
    );
  });

  test('leaves login callbacks and arbitrary schemes on existing handling', () {
    for (final destination in [
      'https://passport.bilibili.com/h5-app/passport/login',
      'callback://login',
      'intent://activity',
      'market://details',
    ]) {
      expect(
        isPredictionAppNavigation(
          current: Uri.parse(PredictionSquare.url),
          destination: Uri.parse(destination),
        ),
        isFalse,
      );
    }
  });

  test('requires the current page to still be the official activity', () {
    for (final current in [
      'https://passport.bilibili.com/h5-app/passport/login',
      'https://www.bilibili.com/blackboard/era/other.html',
      'https://www.bilibili.com.example.com${PredictionSquare.activityPath}',
    ]) {
      expect(
        isPredictionAppNavigation(
          current: Uri.parse(current),
          destination: Uri.parse('bilibili://browser/?url=public-activity'),
        ),
        isFalse,
      );
    }
  });
}
