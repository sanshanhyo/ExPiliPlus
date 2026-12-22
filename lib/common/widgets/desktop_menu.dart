import 'package:material_ui/material_ui.dart';

/// Pointer positions are global, but a menu may belong to a nested navigator.
abstract final class DesktopMenu {
  static const double itemHeight = 36;
  static const double iconGap = 10;
  static const double iconSize = 17;
  static const shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(16)),
  );

  static RelativeRect anchor(
    BuildContext context,
    Offset pointer, {
    bool root = false,
  }) {
    final overlay =
        Navigator.of(
              context,
              rootNavigator: root,
            ).overlay!.context.findRenderObject()!
            as RenderBox;
    final local = overlay.globalToLocal(pointer);
    final size = overlay.size;
    // Leave final layout, flipping and safe-area insets to the popup route.
    final origin = Offset(
      local.dx.clamp(0.0, size.width).toDouble(),
      local.dy.clamp(0.0, size.height).toDouble(),
    );
    return RelativeRect.fromSize(origin & Size.zero, size);
  }

  static Widget label(Widget icon, String text) => Row(
    spacing: iconGap,
    children: [
      IconTheme.merge(
        data: const IconThemeData(size: iconSize),
        child: icon,
      ),
      Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis)),
    ],
  );
}
