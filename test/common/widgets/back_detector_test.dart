import 'package:ex_piliplus/common/widgets/back_detector.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pressMouseButton(WidgetTester tester, int button) async {
  final pointer = await tester.createGesture(
    kind: PointerDeviceKind.mouse,
    buttons: button,
  );
  await pointer.addPointer(location: const Offset(20, 20));
  await pointer.down(const Offset(20, 20));
  await pointer.up();
  await pointer.removePointer();
}

void main() {
  tearDown(() => BackDetector.desktopNavigationHandler = null);

  testWidgets('local recommendation history consumes both mouse side buttons', (
    tester,
  ) async {
    final directions = <bool>[];
    var applicationBackCount = 0;
    BackDetector.desktopNavigationHandler = (forward) {
      directions.add(forward);
      return true;
    };
    await tester.pumpWidget(
      BackDetector(
        onBack: () => applicationBackCount++,
        child: const SizedBox.expand(),
      ),
    );
    await _pressMouseButton(tester, kBackMouseButton);
    await _pressMouseButton(tester, kForwardMouseButton);
    expect(directions, [false, true]);
    expect(applicationBackCount, 0);
  });

  testWidgets(
    'inactive local history preserves normal application navigation',
    (
      tester,
    ) async {
      var applicationBackCount = 0;
      BackDetector.desktopNavigationHandler = (_) => false;
      await tester.pumpWidget(
        BackDetector(
          onBack: () => applicationBackCount++,
          child: const SizedBox.expand(),
        ),
      );
      await _pressMouseButton(tester, kBackMouseButton);
      await _pressMouseButton(tester, kForwardMouseButton);
      expect(applicationBackCount, 1);
    },
  );
}
