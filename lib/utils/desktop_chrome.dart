import 'dart:io' show Platform;

import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

/// Space shared by the compact desktop navigation and native window controls.
abstract final class DesktopChrome {
  static const double sideBarWidth = 64;
  static const double headerHeight = 48;
  // Includes the caption widget's 16px drag margin.
  static const double windowsCaptionWidth = 154;

  static bool get showWindowsCaption =>
      Platform.isWindows && !Pref.showWindowTitleBar;

  static double get sideBarTopInset =>
      Platform.isMacOS && !Pref.showWindowTitleBar ? 32 : 0;

  static EdgeInsets get headerInsets {
    if (Pref.showWindowTitleBar) return EdgeInsets.zero;
    if (Platform.isMacOS) {
      // Standard traffic lights occupy about 80 logical pixels from the edge.
      return const EdgeInsets.only(left: 20);
    }
    if (Platform.isWindows) {
      return const EdgeInsets.only(right: windowsCaptionWidth);
    }
    return EdgeInsets.zero;
  }
}
