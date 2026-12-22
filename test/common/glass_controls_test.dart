import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'code field keeps one native input and filters a complete pasted code',
    (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 176,
                child: GlassCodeField(controller: controller, label: 'Code'),
              ),
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), '123 4567');
      await tester.pumpAndSettle();
      expect(controller.text, '123456');
      expect(find.byType(EditableText), findsOneWidget);
      expect(find.text('6'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'high contrast glass uses an opaque layer without backdrop filtering',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(highContrast: true),
            child: GlassSurface(child: Text('Content')),
          ),
        ),
      );
      expect(
        find.descendant(
          of: find.byType(GlassSurface),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
      expect(find.text('Content'), findsOneWidget);
    },
  );
}
