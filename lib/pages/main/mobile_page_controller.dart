import 'package:material_ui/material_ui.dart';

/// The phone feed and its selection capsule share this scroll position.
class MobilePageController extends PageController {
  MobilePageController({required super.initialPage}) : super(keepPage: false);

  double get progress => hasClients && position.hasContentDimensions
      ? page ?? initialPage.toDouble()
      : initialPage.toDouble();

  Future<void> select(int index, {required bool animated}) async {
    if (!hasClients) return;
    final distance = (progress - index).abs();
    if (!animated || distance < .01) {
      jumpToPage(index);
      return;
    }
    // animateToPage cancels the active scroll from its current position.
    await animateToPage(
      index,
      duration: Duration(milliseconds: (120 + 150 * distance).round()),
      curve: const Cubic(.22, .72, .18, 1),
    );
  }
}
