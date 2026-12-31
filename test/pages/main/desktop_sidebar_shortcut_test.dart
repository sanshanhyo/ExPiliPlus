import 'package:yuri/models/common/desktop_sidebar_shortcut.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('legacy watch later preference keeps notifications available', () {
    expect(DesktopSidebarShortcut.resolve(null, showWatchLater: true), [
      DesktopSidebarShortcut.watchLater,
      DesktopSidebarShortcut.messages,
    ]);
    expect(DesktopSidebarShortcut.resolve(null, showWatchLater: false), [
      DesktopSidebarShortcut.messages,
    ]);
  });
  test('custom order overrides legacy preferences and permits hiding all', () {
    expect(
      DesktopSidebarShortcut.resolve([
        4,
        3,
        1,
        2,
        0,
        3,
        -1,
        DesktopSidebarShortcut.values.length,
      ], showWatchLater: false),
      [
        DesktopSidebarShortcut.offline,
        DesktopSidebarShortcut.favorites,
        DesktopSidebarShortcut.history,
        DesktopSidebarShortcut.messages,
        DesktopSidebarShortcut.watchLater,
      ],
    );
    expect(DesktopSidebarShortcut.resolve([], showWatchLater: true), isEmpty);
  });
}
