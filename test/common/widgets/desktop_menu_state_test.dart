import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'dart:async';

import 'package:ex_piliplus/common/skeleton/skeleton.dart';
import 'package:ex_piliplus/common/widgets/desktop_menu.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('nested overlay clamps pointer to its own bounds', (
    tester,
  ) async {
    late BuildContext inner;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 300,
            height: 200,
            child: Navigator(
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (context) {
                  inner = context;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        ),
      ),
    );
    expect(
      DesktopMenu.anchor(inner, const Offset(260, 210)),
      const RelativeRect.fromLTRB(10, 10, 290, 190),
    );
    expect(
      DesktopMenu.anchor(inner, const Offset(850, -1)),
      const RelativeRect.fromLTRB(300, 0, 0, 200),
    );
  });

  testWidgets('desktop retry waits for completion and allows another attempt', (
    tester,
  ) async {
    final pending = Completer<void>();
    var count = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              HttpError(
                errMsg: 'offline',
                btnText: 'retry',
                onReload: () async {
                  count++;
                  await pending.future;
                },
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('retry'));
    await tester.pump();
    await tester.tap(find.text('retry'));
    expect(count, 1);
    expect(find.byType(GlassMotion), findsOneWidget);
    pending.complete();
    await tester.pumpAndSettle();
    await tester.tap(find.text('retry'));
    expect(count, 2);
    await tester.pumpAndSettle();
  });

  testWidgets('reduced motion keeps skeleton content without shimmer', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Skeleton(child: Text('visible')),
        ),
      ),
    );
    expect(find.text('visible'), findsOneWidget);
    expect(find.byType(ShaderMask), findsNothing);
    await tester.pumpAndSettle();
  });
}
