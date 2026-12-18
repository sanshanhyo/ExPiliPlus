import 'package:ex_piliplus/pages/prediction/rule_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'splits compact headings and numbered rules without breaking decimals',
    () {
      expect(predictionRuleLines('结算规则1. 正确时获得收益2. 错误时不返还注：不足0.1硬币按0处理'), [
        '结算规则',
        '1. 正确时获得收益',
        '2. 错误时不返还',
        '注：不足0.1硬币按0处理',
      ]);
    },
  );
  test('preserves meaningful paragraphs', () {
    expect(predictionRuleLines('参与规则\n每次至少1硬币。\n\n结算规则\n1. 以官方结果为准。'), [
      '参与规则',
      '每次至少1硬币。',
      '结算规则',
      '1. 以官方结果为准。',
    ]);
  });
}
