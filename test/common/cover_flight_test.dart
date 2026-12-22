import 'package:ex_piliplus/common/widgets/video_card/cover_flight.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('same cover in two cards flies once without moving the player', (
    tester,
  ) async {
    final nav = GlobalKey<NavigatorState>();
    final player = GlobalKey();
    final tags = <int, CoverFlight>{};
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        home: Row(
          children: List.generate(
            2,
            (index) => Builder(
              builder: (context) {
                final tag = CoverFlight.identityFor(context, 'same.jpg');
                tags[index] = tag;
                return tag.thumbnail(const SizedBox(width: 100, height: 60));
              },
            ),
          ),
        ),
      ),
    );
    expect(tags[0], isNot(same(tags[1])));
    nav.currentState!.push(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => Stack(
          children: [
            SizedBox.expand(key: player),
            tags[0]!.playerAnchor,
          ],
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    final element = player.currentContext;
    expect(element, isNotNull);
    expect(find.byType(FittedBox), findsOneWidget);
    await tester.pumpAndSettle();
    expect(player.currentContext, same(element));
    nav.currentState!.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(FittedBox), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(Hero), findsNWidgets(2));
  });
}
