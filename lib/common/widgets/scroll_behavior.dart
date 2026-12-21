import 'dart:io' show Platform;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';

const Set<PointerDeviceKind> desktopDragDevices = {
  .touch,
  .mouse,
  .trackpad,
  .stylus,
  .invertedStylus,
  .unknown,
};

class CustomScrollBehavior extends MaterialScrollBehavior {
  const CustomScrollBehavior();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    // The app also uses this behavior for refresh and nested lists on mobile.
    // Keep native wheel, Shift+wheel and trackpad routing in Scrollable.
    // Flutter does not always forward widget.physics in ScrollableDetails.
    final physics =
        details.physics ??
        switch (context.widget) {
          Scrollable(:final physics) => physics,
          _ => null,
        };
    if (!(Platform.isMacOS || Platform.isWindows || Platform.isLinux) ||
        axisDirectionToAxis(details.direction) != Axis.vertical ||
        physics?.allowUserScrolling == false ||
        details.controller is PageController ||
        context.findAncestorWidgetOfExactType<Scrollbar>() != null ||
        context.findAncestorWidgetOfExactType<RawScrollbar>() != null) {
      return child;
    }
    // Nested tab bodies can share a controller. A passive thumb follows
    // depth-zero scroll notifications without claiming a drag or a position.
    return RawScrollbar(
      interactive: false,
      thickness: 5,
      radius: const Radius.circular(3),
      crossAxisMargin: 2,
      thumbColor: Theme.of(context).colorScheme.onSurface
          .withValues(alpha: .36),
      child: child,
    );
  }

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    if (Platform.isAndroid) {
      return StretchingOverscrollIndicator(
        axisDirection: details.direction,
        clipBehavior: details.decorationClipBehavior ?? .hardEdge,
        child: child,
      );
    }
    return child;
  }

  @override
  Set<PointerDeviceKind> get dragDevices => desktopDragDevices;
}

class NoOverscrollIndicator extends CustomScrollBehavior {
  const NoOverscrollIndicator();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}
