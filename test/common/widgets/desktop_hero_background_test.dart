import 'package:ex_piliplus/common/widgets/desktop_hero_background.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final reduced in [false, true]) {
    testWidgets('cover scroll with reduced motion = $reduced', (tester) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      const cover = ValueKey('cover');
      const controls = ValueKey('controls');
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: CustomScrollView(
              controller: scroll,
              slivers: const [
                DesktopHeroBackground(
                  image: SizedBox.expand(key: cover),
                  foreground: SizedBox(key: controls, height: 240),
                ),
                SliverToBoxAdapter(child: SizedBox(height: 1000)),
              ],
            ),
          ),
        ),
      );
      scroll.jumpTo(50);
      await tester.pump();
      expect(tester.getTopLeft(find.byKey(controls)).dy, -50);
      expect(tester.getTopLeft(find.byKey(cover)).dy, reduced ? -50 : -41);
    });
  }
}
