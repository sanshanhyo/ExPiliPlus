import 'dart:convert';

import 'package:ex_piliplus/models/prediction/prediction_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final pageResult = {
    'title': '英雄联盟预测专区',
    'items': [
      {
        'title': 'Tarzan会留在AL吗？',
        'status': '进行中',
        'metadata': '硬币奖池：47.6万　12月20日 00:00封盘',
        'hasMoreOptions': true,
        'options': [
          {'label': '会', 'percent': '17%', 'isCorrect': false},
          {'label': '不会', 'percent': '83%', 'isCorrect': true},
        ],
      },
    ],
  };

  test('parses rendered page fields and preserves partial option marker', () {
    for (final result in [pageResult, jsonEncode(pageResult)]) {
      final snapshot = PredictionSnapshot.fromPageResult(result)!;
      expect(snapshot.title, '英雄联盟预测专区');
      expect(snapshot.items.single.title, 'Tarzan会留在AL吗？');
      expect(snapshot.items.single.options.first.percent, 17);
      expect(snapshot.items.single.options.last.isCorrect, isTrue);
      expect(snapshot.items.single.hasMoreOptions, isTrue);
    }
  });

  test(
    'returns unavailable when rendering has no valid prediction content',
    () {
      for (final value in [
        null,
        '',
        '<html></html>',
        {},
        {'items': []},
        {
          'items': [
            {'title': 'Unavailable'},
          ],
        },
      ]) {
        expect(PredictionSnapshot.fromPageResult(value), isNull);
      }
    },
  );

  test('rejects out of range and malformed percentages', () {
    final snapshot = PredictionSnapshot.fromPageResult({
      'items': [
        {
          'title': 'Question',
          'status': '进行中',
          'metadata': 'Pool',
          'options': [
            {'label': 'A', 'percent': '101%'},
            {'label': 'B', 'percent': '-1%'},
            {'label': 'C', 'percent': 'NaN'},
            {'label': 'D', 'percent': '0%'},
            {'label': 'E', 'percent': '12.5%'},
          ],
        },
      ],
    })!;
    expect(snapshot.items.single.options.map((item) => item.percent), [
      0,
      12.5,
    ]);
  });

  test('merges repeated pages, updates existing percentages and keeps the end marker', () {
    final first = PredictionSnapshot.fromPageResult(pageResult)!;
    final repeated = PredictionSnapshot(
      title: first.title,
      hasMore: false,
      items: [
        PredictionItem(
          title: first.items.single.title,
          status: '已封盘',
          metadata: '更新后的奖池',
          options: const [
            PredictionOption(label: '不会', percent: 80),
            PredictionOption(label: '会', percent: 20),
          ],
        ),
        const PredictionItem(
          title: '第二页新题目',
          status: '进行中',
          metadata: '',
          options: [PredictionOption(label: 'A', percent: 100)],
        ),
      ],
    );
    final merged = first.merge(repeated);
    expect(merged.items.length, 2);
    expect(merged.items.first.metadata, '更新后的奖池');
    expect(merged.items.last.title, '第二页新题目');
    expect(merged.hasMore, isFalse);
  });
}
