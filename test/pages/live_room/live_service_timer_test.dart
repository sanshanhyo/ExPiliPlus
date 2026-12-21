import 'dart:async';

import 'package:ex_piliplus/pages/live_room/live_service_timer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'late heartbeat cannot revive a stopped room or replace a newer session',
    (tester) async {
      final timer = LiveServiceTimer();
      final old = Completer<Duration?>();
      var count = 0;
      timer.start(() {
        count++;
        return old.future;
      });
      await tester.pump(const Duration(minutes: 2));
      expect(count, 1);
      timer
        ..stop()
        ..start(() async {
          count++;
          return const Duration(seconds: 5);
        });
      old.complete(const Duration(seconds: 1));
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      expect(count, 2);
      await tester.pump(const Duration(seconds: 1));
      expect(count, 3);
      timer.stop();
      await tester.pump(const Duration(minutes: 2));
      expect(count, 3);
    },
  );
  testWidgets('invalid interval stops rather than scheduling a busy loop', (
    tester,
  ) async {
    final timer = LiveServiceTimer()..start(() async => Duration.zero);
    await tester.pump();
    expect(timer.running, false);
  });
}
