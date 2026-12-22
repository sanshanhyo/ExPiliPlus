import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:material_ui/material_ui.dart';

/// The phone feed and its selection capsule share this scroll position.
class MobilePageController extends PageController {
  MobilePageController({required super.initialPage}) : super(keepPage: false);

  VisualEffects effects = const VisualEffects();
  double get progress => hasClients && position.hasContentDimensions
      ? page ?? initialPage.toDouble()
      : initialPage.toDouble();

  Future<void> select(int index, {required bool animated}) async {
    if (!hasClients) return;
    final distance = (progress - index).abs();
    if (!animated || effects.reduced || distance < .01) {
      jumpToPage(index);
      return;
    }
    // animateToPage cancels the active scroll from its current position.
    await animateToPage(
      index,
      duration: effects.duration((120 + 150 * distance).round()),
      curve: const Cubic(.22, .72, .18, 1),
    );
  }
}
