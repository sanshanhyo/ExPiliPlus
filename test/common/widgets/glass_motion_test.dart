import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/custom_toast.dart'
    show LoadingWidget;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('motion adapts to small controls and respects reduced motion', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: Column(
              children: [
                GlassMotion.dots(),
                GlassMotion.wave(),
                SizedBox.square(dimension: 16, child: GlassMotion.ring()),
                GlassProgress(value: .5),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GlassMotion), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });
  testWidgets('very short operations never show a loading capsule', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Center(child: LoadingWidget('Working'))),
    );
    await tester.pump(const Duration(milliseconds: 240));
    expect(find.text('Working'), findsNothing);
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('Working'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
