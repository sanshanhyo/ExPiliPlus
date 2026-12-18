import 'package:ex_piliplus/pages/common/browsing_activity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('suspends polling behind routes, hidden tabs and inactive app', (
    tester,
  ) async {
    final nav = GlobalKey<NavigatorState>();
    final enabled = ValueNotifier(true);
    addTearDown(enabled.dispose);
    bool? active;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        home: ValueListenableBuilder(
          valueListenable: enabled,
          builder: (_, visible, _) => TickerMode(
            enabled: visible,
            child: BrowsingActivity(
              builder: (_, value) {
                active = value;
                return const SizedBox();
              },
            ),
          ),
        ),
      ),
    );
    expect(active, isTrue);
    enabled.value = false;
    await tester.pump();
    expect(active, isFalse);
    enabled.value = true;
    await tester.pump();
    expect(active, isTrue);
    nav.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const SizedBox()),
    );
    await tester.pumpAndSettle();
    expect(active, isFalse);
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    expect(active, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(active, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(active, isTrue);
  });
}
