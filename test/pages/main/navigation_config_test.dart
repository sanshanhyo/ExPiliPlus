import 'package:ex_piliplus/models/common/nav_bar_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const home = NavigationBarType.home;
  const dynamics = NavigationBarType.dynamics;
  const mine = NavigationBarType.mine;

  test('desktop defaults to Home and Feed', () {
    expect(NavigationBarType.resolveOrder(null, desktop: true), [
      home,
      dynamics,
    ]);
    expect(NavigationBarType.resolveOrder([], desktop: true), [home, dynamics]);
  });

  test(
    'desktop preserves the order and start index of visible destinations',
    () {
      final pages = NavigationBarType.resolveOrder(
        [dynamics.index, mine.index, home.index],
        desktop: true,
      );

      expect(pages, [dynamics, home]);
      expect(NavigationBarType.resolveStartIndex(pages, home.index), 1);
      expect(NavigationBarType.resolveStartIndex(pages, mine.index), 0);
    },
  );

  test('desktop keeps a single remaining destination and starts there', () {
    final pages = NavigationBarType.resolveOrder(
      [mine.index, dynamics.index],
      desktop: true,
    );

    expect(pages, [dynamics]);
    expect(NavigationBarType.resolveStartIndex(pages, home.index), 0);
    expect(NavigationBarType.resolveStartIndex(pages, mine.index), 0);
  });

  test('desktop starts on Home if My page was the only destination', () {
    final pages = NavigationBarType.resolveOrder([mine.index], desktop: true);

    expect(pages, [home]);
    expect(NavigationBarType.resolveStartIndex(pages, mine.index), 0);
  });

  test('unrecognized and repeated entries cannot create invalid indices', () {
    final pages = NavigationBarType.resolveOrder(
      [-1, 'home', 99, dynamics.index, dynamics.index],
      desktop: true,
    );

    expect(pages, [dynamics]);
    expect(NavigationBarType.resolveStartIndex(pages, 99), 0);
  });

  test('mobile keeps the My destination and saved start page', () {
    expect(NavigationBarType.resolveOrder(null, desktop: false), [
      home,
      dynamics,
      mine,
    ]);
    final pages = NavigationBarType.resolveOrder(
      [dynamics.index, mine.index],
      desktop: false,
    );

    expect(pages, [dynamics, mine]);
    expect(NavigationBarType.resolveStartIndex(pages, mine.index), 1);
  });
}
