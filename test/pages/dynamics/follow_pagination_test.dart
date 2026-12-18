import 'package:ex_piliplus/models/dynamics/up.dart';
import 'package:ex_piliplus/pages/dynamics/follow_pagination.dart';
import 'package:flutter_test/flutter_test.dart';

FollowUpModel _batch(List<int> mids, {String? offset}) =>
    FollowUpModel.fromUpList({
      'items': [
        for (final mid in mids) {'mid': mid},
      ],
      'has_more': offset != null,
      'offset': offset,
    });

void main() {
  test('empty recent activity does not terminate all-followed pagination', () {
    final pager = FollowPagination(showAll: true);
    expect(pager.accept(_batch([]), first: true), isEmpty);
    expect(pager.hasNext, isTrue);
    expect(pager.page, 1);
    expect(pager.offset, isNotNull);
    expect(pager.accept(_batch([1, 2]), first: false), hasLength(2));
    expect(pager.page, 2);
    expect(pager.accept(_batch([2, 3, 3]), first: false).single.mid, 3);
    pager.accept(_batch([]), first: false);
    expect(pager.hasNext, isFalse);
    pager.reset();
    expect(pager.offset, isNull);
    expect(pager.page, 1);
    pager.accept(_batch([1]), first: true);
    expect(pager.accept(_batch([1, 2]), first: false).single.mid, 2);
  });

  test('recent activity stops on a repeated cursor', () {
    final pager = FollowPagination(showAll: false)
      ..accept(_batch([1], offset: 'next'), first: true);
    expect(pager.hasNext, isTrue);
    pager.accept(_batch([1, 2], offset: 'next'), first: false);
    expect(pager.hasNext, isFalse);
  });
}
