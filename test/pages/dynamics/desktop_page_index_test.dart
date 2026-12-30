import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/pages/dynamics/desktop_page_index.dart';

typedef _Post = (String?, int);

void main() {
  var visits = 0;
  late DesktopPageIndex<_Post> index;

  setUp(() {
    visits = 0;
    index = DesktopPageIndex(
      idOf: (item) => item.$1,
      isBlocked: (item, blocked) {
        visits++;
        return blocked.contains(item.$2);
      },
    );
  });

  test('ordinary paging visits only the new page and keeps unknown IDs', () {
    final rows = index.merge(null, [('a', 1), (null, 2), ('', 3)], {});
    final result = index.merge(
      rows,
      [('a', 1), (null, 2), ('', 3), ('b', 4)],
      {},
    );
    expect(result, same(rows));
    expect(visits, 7);
    expect(result.map((item) => item.$1), ['a', null, '', null, '', 'b']);
  });

  test('rechecks old rows for in-flight changes to same-size blocklists', () {
    final blocked = {2};
    final first = index.merge(null, [('a', 1), ('b', 2)], blocked);
    blocked
      ..clear()
      ..add(1);
    final next = index.merge(first, [('a', 4), ('b', 2)], blocked);
    expect(next, [('a', 4), ('b', 2)]);
    expect(first, [('a', 1)]);
  });

  test('manual removal, list replacement and refresh invalidate old IDs', () {
    final first = index.merge(null, [('a', 1), ('b', 2)], {});
    first.removeAt(0);
    final second = index.merge(first, [('a', 1)], {});
    expect(second, [('b', 2), ('a', 1)]);
    expect(index.merge([('c', 1), ('d', 2)], [('a', 3)], {}), [
      ('c', 1),
      ('d', 2),
      ('a', 3),
    ]);
    expect(index.merge(null, [('a', 1)], {}), [('a', 1)]);
  });

  test('end of feed releases the index without clearing the visible rows', () {
    final rows = index.merge(null, [('a', 1)], {});
    index.clear();
    expect(index.merge(rows, [('a', 1), ('b', 2)], {}), [('a', 1), ('b', 2)]);
    expect(rows, [('a', 1)]);
  });
}
