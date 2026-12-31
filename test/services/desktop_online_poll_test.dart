import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/services/desktop_online_poll.dart';

void main() {
  testWidgets('hidden playback has no viewer polling and catches up once', (
    tester,
  ) async {
    var calls = 0;
    final poll = DesktopOnlinePoll(
      () async {
        calls++;
        return null;
      },
      onValue: (_) {},
      now: tester.binding.clock.now,
    );
    addTearDown(poll.dispose);
    poll.setForeground(true);
    await tester.pump(const Duration(seconds: 10));
    expect(calls, 2);
    poll.setForeground(false);
    await tester.pump(const Duration(minutes: 30));
    expect(calls, 2);
    poll
      ..setForeground(true)
      ..setForeground(true);
    expect(calls, 3);
    poll.dispose();
    await tester.pump(const Duration(minutes: 1));
    expect(calls, 3);
  });

  testWidgets('repeated focus changes respect the original deadline', (
    tester,
  ) async {
    var calls = 0;
    final poll = DesktopOnlinePoll(
      () async {
        calls++;
        return null;
      },
      onValue: (_) {},
      now: tester.binding.clock.now,
    )..setForeground(true);
    addTearDown(poll.dispose);
    for (var n = 0; n < 9; n++) {
      poll.setForeground(false);
      await tester.pump(const Duration(seconds: 1));
      poll.setForeground(true);
    }
    expect(calls, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(calls, 2);
    poll.dispose();
  });

  testWidgets('hidden episode changes coalesce and closing prevents restart', (
    tester,
  ) async {
    var calls = 0;
    final poll = DesktopOnlinePoll(
      () async {
        calls++;
        return null;
      },
      onValue: (_) {},
      now: tester.binding.clock.now,
    )
      ..setForeground(true)
      ..setForeground(false);
    await poll.refresh();
    await poll.refresh();
    expect(calls, 1);
    poll
      ..setForeground(true)
      ..dispose()
      ..setForeground(false)
      ..setForeground(true);
    await poll.refresh();
    await tester.pump(const Duration(minutes: 1));
    expect(calls, 2);
  });

  testWidgets('slow responses do not overlap or start a catch-up burst', (
    tester,
  ) async {
    final requests = <Completer<String>>[];
    final seen = <String>[];
    final poll = DesktopOnlinePoll(
      () => (requests..add(Completer<String>())).last.future,
      onValue: seen.add,
      now: tester.binding.clock.now,
    )..setForeground(true);
    addTearDown(poll.dispose);
    await tester.pump(const Duration(seconds: 45));
    expect(requests, hasLength(1));
    requests.single.complete('current');
    await tester.pump();
    await tester.pump(const Duration(seconds: 9));
    expect(requests, hasLength(1));
    await tester.pump(const Duration(seconds: 1));
    expect(requests, hasLength(2));
    requests.last.completeError(Exception('timeout'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    expect(requests, hasLength(3));
    expect(seen, ['current']);
    poll.dispose();
  });

  testWidgets(
    'discard late results across episode, focus and exit boundaries',
    (tester) async {
      final requests = <Completer<String>>[];
      final seen = <String>[];
      final poll = DesktopOnlinePoll(
        () => (requests..add(Completer<String>())).last.future,
        onValue: seen.add,
        now: tester.binding.clock.now,
      )..setForeground(true);
      addTearDown(poll.dispose);
      unawaited(poll.refresh());
      requests[1].complete('current');
      requests[0].complete('old episode');
      await tester.pump();
      expect(seen, ['current']);
      await tester.pump(const Duration(seconds: 10));
      poll.setForeground(false);
      await tester.pump(const Duration(seconds: 15));
      poll.setForeground(true);
      requests[3].complete('focused');
      requests[2].complete('before blur');
      await tester.pump();
      unawaited(poll.refresh());
      poll.dispose();
      requests[4].complete('closed');
      await tester.pump(const Duration(minutes: 1));
      expect(requests, hasLength(5));
      expect(seen, ['current', 'focused']);
    },
  );
}
