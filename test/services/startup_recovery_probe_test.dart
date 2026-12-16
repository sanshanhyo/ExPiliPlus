import 'dart:io';

import 'package:ex_piliplus/pages/root/startup_recovery_page.dart';
import 'package:ex_piliplus/services/startup_journal.dart';
import 'package:ex_piliplus/services/startup_recovery.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

class _Decision implements StartupDecision {
  const _Decision(this.mode, this.attemptId);
  @override
  final StartupMode mode;
  @override
  final int attemptId;
  @override
  Map<String, Object?>? get lastKnownGood => null;
  @override
  bool get recoveryStarted => false;
  @override
  String get stage => 'test';
}

// These tests isolate classification of real rendered Flutter errors. Separate
// recovery-flow tests exercise the real journal and Hive persistence together.
class _Journal extends StartupJournal {
  _Journal() : super(File('not-used-by-render-test'));
  int failures = 0;
  int healthy = 0;
  @override
  Future<StartupDecision> begin({
    required String buildId,
    String? recoveryRequestId,
  }) async => const _Decision(StartupMode.normal, 1);
  @override
  Future<void> setForeground(bool foreground, {required int attemptId}) async {}
  @override
  Future<void> recordStage(String stage, {required int attemptId}) async {}
  @override
  Future<StartupDecision> recordFailure({required int attemptId}) async {
    failures++;
    return const _Decision(StartupMode.recover, 2);
  }

  @override
  Future<void> markHealthy({
    required int attemptId,
    required Map<String, Object?> startupConfig,
  }) async {
    healthy++;
  }
}

class _UnavailableJournal extends _Journal {
  @override
  Future<StartupDecision> begin({
    required String buildId,
    String? recoveryRequestId,
  }) async {
    throw const FileSystemException('journal unavailable');
  }
}

class _Settings implements Box<dynamic> {
  final data = <dynamic, dynamic>{};
  @override
  bool get isOpen => true;
  @override
  bool containsKey(dynamic key) => data.containsKey(key);
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => data[key] ?? defaultValue;
  @override
  Future<void> deleteAll(Iterable<dynamic> keys) async {
    for (final key in keys) {
      data.remove(key);
    }
  }

  @override
  Future<void> putAll(Map<dynamic, dynamic> entries) async {
    data.addAll(entries);
  }

  @override
  Future<void> flush() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Throws extends StatelessWidget {
  const _Throws();
  @override
  Widget build(BuildContext context) => throw StateError('render regression');
}

void main() {
  late _Journal journal;
  late StartupRecoveryController controller;
  var restarts = 0;

  Future<void> runProbe(Future<void> Function() body) async {
    journal = _Journal();
    restarts = 0;
    controller = StartupRecoveryController(
      journal: journal,
      restartApp: () async {
        restarts++;
      },
      firstFrameRasterized: Future.value(),
      stabilityWindow: const Duration(seconds: 1),
    );
    try {
      await controller.begin('test-build');
      await controller.settingsReady(_Settings());
      await body();
    } finally {
      // The binding verifies ErrorWidget.builder before package:test teardown.
      // Create and restore the production hook within the widget test itself.
      controller.dispose();
    }
  }

  Future<void> mount(
    WidgetTester tester,
    Widget child, {
    GlobalKey<NavigatorState>? navigatorKey,
  }) => tester.pumpWidget(
    StartupRecoveryHost(
      controller: controller,
      child: MaterialApp(
        navigatorKey: navigatorKey,
        home: StartupReady(controller: controller, child: child),
      ),
    ),
  );

  testWidgets(
    'a small content error does not reset working startup UI',
    (
      tester,
    ) => runProbe(() async {
      await mount(
        tester,
        const Scaffold(
          body: Column(
            children: [
              Text('Working app'),
              SizedBox(width: 100, height: 100, child: _Throws()),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isA<StateError>());
      await tester.pump(const Duration(seconds: 2));
      expect(journal.failures, 0);
      expect(restarts, 0);
      expect(journal.healthy, 1);
    }),
  );

  testWidgets(
    'an offstage full-size error cannot cause recovery',
    (
      tester,
    ) => runProbe(() async {
      await mount(
        tester,
        const Stack(
          children: [
            SizedBox.expand(child: Text('Working app')),
            Offstage(offstage: true, child: SizedBox.expand(child: _Throws())),
          ],
        ),
      );
      expect(tester.takeException(), isA<StateError>());
      await tester.pump(const Duration(seconds: 2));
      expect(journal.failures, 0);
      expect(restarts, 0);
      expect(journal.healthy, 1);
    }),
  );

  testWidgets(
    'a different full-page route error leaves startup settings alone',
    (tester) => runProbe(() async {
      final navigator = GlobalKey<NavigatorState>();
      await mount(
        tester,
        const Scaffold(body: Text('Working app')),
        navigatorKey: navigator,
      );
      navigator.currentState!.push<void>(
        PageRouteBuilder<void>(
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (_, _, _) => const _Throws(),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isA<StateError>());
      await tester.pump(const Duration(seconds: 2));
      expect(journal.failures, 0);
      expect(restarts, 0);
      expect(journal.healthy, 1);
    }),
  );

  testWidgets(
    'a painted full startup error schedules exactly one safe restart',
    (tester) => runProbe(() async {
      await mount(tester, const _Throws());
      expect(tester.takeException(), isA<StateError>());
      await tester.pump();
      await tester.pump();
      expect(journal.failures, 1);
      expect(restarts, 1);
      expect(journal.healthy, 0);
      expect(find.text('Safe startup'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(restarts, 1);
    }),
  );

  testWidgets(
    'a healthy gray screen is judged by build completion',
    (
      tester,
    ) => runProbe(() async {
      await mount(
        tester,
        const SizedBox.expand(child: ColoredBox(color: Colors.grey)),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(journal.failures, 0);
      expect(restarts, 0);
      expect(journal.healthy, 1);
    }),
  );
  testWidgets(
    'native ready still waits for painted UI when journal is unavailable',
    (tester) async {
      final signals = <String>[];
      final local = StartupRecoveryController(
        journal: _UnavailableJournal(),
        restartApp: () async {},
        onReady: signals.add,
        firstFrameRasterized: Future<void>.value(),
        stabilityWindow: const Duration(seconds: 1),
      );
      try {
        await local.begin('test');
        expect(signals, isEmpty);
        expect(local.status.value, StartupRecoveryStatus.starting);
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: StartupReady(
              controller: local,
              child: const SizedBox.expand(),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 2));
        expect(signals, ['healthy']);
      } finally {
        local.dispose();
      }
    },
  );
}
