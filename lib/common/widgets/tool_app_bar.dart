import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

/// Keep the desktop panel's leading control and use the library chrome on phones.
PreferredSizeWidget toolAppBar({
  required Widget title,
  Widget? leading,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
  ShapeBorder? shape,
}) {
  if (PlatformUtils.isMobile) {
    return LibraryAppBar(
      title: title,
      leading: leading,
      actions: actions,
      bottom: bottom,
    );
  }
  return AppBar(
    title: title,
    leading: leading,
    actions: actions,
    bottom: bottom,
    shape: shape,
  );
}
