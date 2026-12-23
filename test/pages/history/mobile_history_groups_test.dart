import 'package:ex_piliplus/models_new/history/history.dart';
import 'package:ex_piliplus/models_new/history/list.dart';
import 'package:ex_piliplus/pages/history/widgets/history_dates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 1, 2, 0, 1);
  HistoryItemModel at(int days) => HistoryItemModel(
    history: History(),
    viewAt: DateTime(2026, 1, 2 - days).millisecondsSinceEpoch ~/ 1000,
  );

  test('History groups maintain offsets across a year and week boundary', () {
    final entries = [0, 0, 1, 2, 5, 6, 7, 8].map(at).toList();
    final groups = historyGroups(entries, now);
    expect(groups.map((g) => g.start), [0, 2, 3, 6, 7]);
    expect(groups.map((g) => g.count), [2, 1, 3, 1, 1]);
    entries.add(at(8));
    expect(historyGroups(entries, now).last.count, 2);
  });

  test('Empty and unknown timestamps never produce a synthetic epoch day', () {
    expect(historyGroups([], now), isEmpty);
    final groups = historyGroups([
      at(0),
      HistoryItemModel(history: History()),
    ], now);
    expect(groups.last.day, isNull);
    expect(groups.last.start, 1);
  });
}
