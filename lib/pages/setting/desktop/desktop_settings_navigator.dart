import 'package:get/get.dart';
import 'package:yuri/router/mobile_page_route.dart';
import 'package:material_ui/material_ui.dart';

/// Opens a detail page inside the settings window while keeping the category
/// rail, underlying settings and the original application page in place.
class DesktopSettingsNavigator extends InheritedWidget {
  const DesktopSettingsNavigator({
    super.key,
    required this.openPage,
    required this.replaceWindow,
    required super.child,
  });

  final Future<T?> Function<T>(
    String title,
    WidgetBuilder builder, {
    required bool hasOwnTitle,
  })
  openPage;

  /// Open a standalone route over the original page, outside the inner panel.
  final ValueChanged<String> replaceWindow;

  static DesktopSettingsNavigator? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<DesktopSettingsNavigator>();

  static DesktopSettingsNavigator of(BuildContext context) => maybeOf(context)!;

  Future<T?> push<T>(
    String title,
    WidgetBuilder builder, {
    bool hasOwnTitle = false,
  }) => openPage<T>(title, builder, hasOwnTitle: hasOwnTitle);

  @override
  bool updateShouldNotify(DesktopSettingsNavigator oldWidget) =>
      openPage != oldWidget.openPage ||
      replaceWindow != oldWidget.replaceWindow;
}

/// Keeps an existing named destination working when entered outside settings.
Future<T?>? openNamedSettingsDetail<T>(
  BuildContext context, {
  required String route,
  required String title,
  required WidgetBuilder builder,
  Map<String, dynamic>? arguments,
}) {
  final settings = DesktopSettingsNavigator.maybeOf(context);
  return settings == null
      ? Get.toNamed<T>(route, arguments: arguments)
      : settings.push<T>(title, builder, hasOwnTitle: true);
}

/// Keep a picker or sub-editor on the same navigation stack as its owner.
Future<T?> openLocalSettingsDetail<T>(
  BuildContext context,
  String title,
  Widget Function() page,
) {
  final settings = DesktopSettingsNavigator.maybeOf(context);
  return settings == null
      ? Navigator.of(context).push<T>(MobilePageRoute.local<T>(page: page))
      : settings.push<T>(title, (_) => page(), hasOwnTitle: true);
}
