import 'dart:convert';
import 'dart:io';

import 'package:ex_piliplus/services/startup_journal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;
  late File file;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('startup-journal-test-');
    file = File('${directory.path}/startup.json');
  });

  tearDown(() => directory.delete(recursive: true));

  Future<(StartupJournal, StartupDecision)> launch([
    String build = 'build-1',
  ]) async {
    final journal = StartupJournal(file);
    return (journal, await journal.begin(buildId: build));
  }

  const goodConfig = <String, Object?>{
    'version': 1,
    'values': {
      'navBarSort': [1, 2],
      'defaultHomePage': 1,
    },
  };

  test(
    'native manual recovery request is durable and cannot repeat itself',
    () async {
      final (first, decision) = await launch();
      await first.markHealthy(
        attemptId: decision.attemptId,
        startupConfig: goodConfig,
      );
      final safe = StartupJournal(file);
      final recovering = await safe.begin(
        buildId: 'build-1',
        recoveryRequestId: 'manual-1',
      );
      expect(recovering.mode, StartupMode.recover);
      expect(recovering.lastKnownGood, goodConfig);
      // Simulate process death before the native request file could be removed.
      final repeated = await StartupJournal(file)
          .begin(buildId: 'build-1', recoveryRequestId: 'manual-1');
      expect(repeated.mode, StartupMode.blocked);
      final explicitRetry = await StartupJournal(file)
          .begin(buildId: 'build-1', recoveryRequestId: 'manual-2');
      expect(explicitRetry.mode, StartupMode.recover);
      expect(explicitRetry.lastKnownGood, goodConfig);
    },
  );

  test(
    'first install records a pending launch without inventing a snapshot',
    () async {
      final (journal, decision) = await launch();

      expect(decision.mode, StartupMode.normal);
      expect(decision.lastKnownGood, isNull);
      expect(decision.stage, 'starting');
      expect(
        (jsonDecode(await file.readAsString()) as Map)['status'],
        'normal',
      );
      expect(
        (await journal.begin(buildId: 'build-1')).attemptId,
        decision.attemptId,
      );
    },
  );

  test(
    'two unfinished foreground launches consume one automatic safe attempt',
    () async {
      expect((await launch()).$2.mode, StartupMode.normal);
      expect((await launch()).$2.mode, StartupMode.normal);
      final (_, safe) = await launch();
      expect(safe.mode, StartupMode.recover);
      expect(safe.recoveryStarted, isTrue);
      expect(safe.lastKnownGood, isNull);

      // A failed safe startup must not cause an endless sequence of safe boots.
      expect((await launch()).$2.mode, StartupMode.blocked);
      expect((await launch()).$2.mode, StartupMode.blocked);
    },
  );

  test(
    'scheduled recovery gets its first attempt on the next launch',
    () async {
      final (journal, normal) = await launch();
      final scheduled = await journal.recordFailure(
        attemptId: normal.attemptId,
      );
      expect(scheduled.mode, StartupMode.recover);
      expect(scheduled.recoveryStarted, isFalse);

      final (_, safe) = await launch();
      expect(safe.mode, StartupMode.recover);
      expect(safe.recoveryStarted, isTrue);
      expect((await launch()).$2.mode, StartupMode.blocked);
    },
  );

  test(
    'duplicate failures and late frames cannot consume or finish recovery',
    () async {
      final (journal, normal) = await launch();
      final scheduled = await journal.recordFailure(
        attemptId: normal.attemptId,
      );
      final duplicate = await journal.recordFailure(
        attemptId: normal.attemptId,
      );
      expect(duplicate.attemptId, scheduled.attemptId);
      expect(duplicate.recoveryStarted, isFalse);

      await journal.markHealthy(
        attemptId: normal.attemptId,
        startupConfig: goodConfig,
      );
      expect(journal.decision.lastKnownGood, isNull);
      final (safeJournal, safe) = await launch();
      expect(safe.recoveryStarted, isTrue);
      expect(
        (await safeJournal.begin(buildId: 'build-1')).attemptId,
        safe.attemptId,
      );

      final blocked = await safeJournal.recordFailure(
        attemptId: safe.attemptId,
      );
      await safeJournal.markHealthy(
        attemptId: safe.attemptId,
        startupConfig: goodConfig,
      );
      expect(safeJournal.decision.mode, StartupMode.blocked);
      expect(safeJournal.decision.lastKnownGood, isNull);
      expect(
        (await safeJournal.recordFailure(attemptId: safe.attemptId)).attemptId,
        blocked.attemptId,
      );
    },
  );

  test(
    'a failed safe boot stays blocked until an explicit manual retry',
    () async {
      final (journal, normal) = await launch();
      await journal.recordFailure(
        attemptId: normal.attemptId,
      );
      final (safeJournal, safe) = await launch();
      await safeJournal.recordFailure(attemptId: safe.attemptId);

      final (next, blocked) = await launch();
      expect(blocked.mode, StartupMode.blocked);
      final manual = await next.retryRecovery();
      expect(manual.mode, StartupMode.recover);
      expect(manual.recoveryStarted, isFalse);
      expect((await next.retryRecovery()).attemptId, manual.attemptId);

      final (retryJournal, retry) = await launch();
      expect(retry.mode, StartupMode.recover);
      await retryJournal.markHealthy(
        attemptId: retry.attemptId,
        startupConfig: goodConfig,
      );
      expect((await launch()).$2.mode, StartupMode.normal);
    },
  );

  test('known good settings survive a failed or interrupted restore', () async {
    final (journal, initial) = await launch();
    await journal.markHealthy(
      attemptId: initial.attemptId,
      startupConfig: goodConfig,
    );
    final (failedJournal, failed) = await launch();
    final scheduled = await failedJournal.recordFailure(
      attemptId: failed.attemptId,
    );
    expect(scheduled.lastKnownGood, goodConfig);

    final (recoverJournal, safe) = await launch();
    await recoverJournal.recordStage(
      'restoringNavigation',
      attemptId: safe.attemptId,
    );
    // Simulate the process dying part way through a selective settings write.
    final (_, blocked) = await launch();
    expect(blocked.mode, StartupMode.blocked);
    expect(blocked.lastKnownGood, goodConfig);
  });

  test(
    'snapshot is deeply copied before queued writes and stays immutable',
    () async {
      final (journal, normal) = await launch();
      final list = <Object?>[0, 1];
      final mutable = <String, Object?>{
        'version': 1,
        'values': {'navBarSort': list},
      };
      final healthy = journal.markHealthy(
        attemptId: normal.attemptId,
        startupConfig: mutable,
      );
      list.add(2);
      mutable['version'] = 99;
      await healthy;
      final snapshot = journal.decision.lastKnownGood!;
      expect(snapshot['version'], 1);
      final values = snapshot['values'] as Map<String, Object?>;
      expect(values['navBarSort'], [0, 1]);
      expect(() => snapshot['version'] = 2, throwsUnsupportedError);
      expect(() => values['navBarSort'] = [], throwsUnsupportedError);
      expect(
        () => (values['navBarSort'] as List).add(3),
        throwsUnsupportedError,
      );
      expect((await launch()).$2.lastKnownGood, snapshot);
    },
  );

  test(
    'healthy startup clears prior incomplete count and ignores later errors',
    () async {
      await launch();
      final (journal, normal) = await launch();
      await journal.markHealthy(
        attemptId: normal.attemptId,
        startupConfig: goodConfig,
      );
      expect(
        (await journal.recordFailure(attemptId: normal.attemptId)).mode,
        StartupMode.normal,
      );
      expect((await launch()).$2.mode, StartupMode.normal);
      expect((await launch()).$2.mode, StartupMode.normal);
    },
  );

  test(
    'backgrounded startup does not count as an unexplained failure',
    () async {
      for (var count = 0; count < 4; count++) {
        final (journal, normal) = await launch();
        expect(normal.mode, StartupMode.normal);
        await journal.setForeground(false, attemptId: normal.attemptId);
      }
      expect((await launch()).$2.mode, StartupMode.normal);
    },
  );

  test('foreground resume rearms a pending startup and background cannot finish it', () async {
    final (journal, normal) = await launch();
    await journal.setForeground(false, attemptId: normal.attemptId);
    await journal.markHealthy(
      attemptId: normal.attemptId,
      startupConfig: goodConfig,
    );
    expect(journal.decision.lastKnownGood, isNull);
    await journal.setForeground(true, attemptId: normal.attemptId);
    expect((await launch()).$2.mode, StartupMode.normal);
    expect((await launch()).$2.mode, StartupMode.recover);
  });

  test(
    'known background interruption does not spend a safe startup attempt',
    () async {
      final (journal, normal) = await launch();
      await journal.recordFailure(
        attemptId: normal.attemptId,
      );
      final (safeJournal, safe) = await launch();
      await safeJournal.setForeground(false, attemptId: safe.attemptId);
      final (_, retry) = await launch();
      expect(retry.mode, StartupMode.recover);
      expect(retry.recoveryStarted, isTrue);
    },
  );

  test('new build can start normally after a blocked old build', () async {
    final (journal, normal) = await launch();
    await journal.markHealthy(
      attemptId: normal.attemptId,
      startupConfig: goodConfig,
    );
    final (next, nextAttempt) = await launch();
    await next.recordFailure(
      attemptId: nextAttempt.attemptId,
    );
    final (safeJournal, safe) = await launch();
    await safeJournal.recordFailure(attemptId: safe.attemptId);
    final (_, upgraded) = await launch('build-2');
    expect(upgraded.mode, StartupMode.normal);
    expect(upgraded.lastKnownGood, goodConfig);
    expect((await launch('build-2')).$2.mode, StartupMode.normal);
  });

  test(
    'a corrupt primary keeps the known good backup without resetting settings',
    () async {
      final (journal, normal) = await launch();
      await journal.markHealthy(
        attemptId: normal.attemptId,
        startupConfig: goodConfig,
      );
      await launch(); // Backup now contains the committed healthy snapshot.
      await file.writeAsString('{interrupted json');

      final (_, recoveredRecord) = await launch();
      expect(recoveredRecord.mode, StartupMode.normal);
      expect(recoveredRecord.lastKnownGood, goodConfig);
    },
  );

  test(
    'corrupt primary retains explicit recovery intent from a valid backup',
    () async {
      final (journal, normal) = await launch();
      await journal.recordFailure(
        attemptId: normal.attemptId,
      );
      await launch();
      // Its backup holds the explicit scheduled intent, which is trustworthy.
      await file.writeAsString('bad json');
      expect((await launch()).$2.mode, StartupMode.recover);
    },
  );

  test('corrupt records alone do not cause a settings rollback', () async {
    await file.writeAsString('invalid');
    await File('${file.path}.backup').writeAsString('invalid');
    final (_, normal) = await launch();
    expect(normal.mode, StartupMode.normal);
    expect(normal.lastKnownGood, isNull);
    expect((await launch()).$2.mode, StartupMode.normal);
    expect((await launch()).$2.mode, StartupMode.recover);
  });

  test(
    'an uncommitted temporary write cannot replace a healthy journal',
    () async {
      final (journal, normal) = await launch();
      await journal.markHealthy(
        attemptId: normal.attemptId,
        startupConfig: goodConfig,
      );
      await File('${file.path}.tmp').writeAsString('unfinished future record');
      final (_, next) = await launch();
      expect(next.mode, StartupMode.normal);
      expect(next.lastKnownGood, goodConfig);
    },
  );

  test(
    'invalid snapshots leave good state untouched and do not poison writes',
    () async {
      final (journal, normal) = await launch();
      expect(
        () => journal.markHealthy(
          attemptId: normal.attemptId,
          startupConfig: {'bad': double.nan},
        ),
        throwsFormatException,
      );
      final cyclic = <Object?>[];
      cyclic.add(cyclic);
      expect(
        () => journal.markHealthy(
          attemptId: normal.attemptId,
          startupConfig: {'bad': cyclic},
        ),
        throwsFormatException,
      );
      await expectLater(
        journal.recordStage('', attemptId: normal.attemptId),
        throwsArgumentError,
      );
      await journal.recordStage('readyForUi', attemptId: normal.attemptId);
      await journal.markHealthy(
        attemptId: normal.attemptId,
        startupConfig: goodConfig,
      );
      expect((await launch()).$2.lastKnownGood, goodConfig);
    },
  );

  test(
    'failed atomic replacement preserves in-memory state and can be retried',
    () async {
      final (journal, normal) = await launch();
      final saved = await file.rename('${file.path}.saved');
      await Directory(file.path).create();
      await expectLater(
        journal.recordStage('mustNotCommit', attemptId: normal.attemptId),
        throwsA(isA<FileSystemException>()),
      );
      expect(journal.decision.stage, 'starting');
      await Directory(file.path).delete();
      await saved.rename(file.path);
      await journal.recordStage('canRetry', attemptId: normal.attemptId);
      expect(journal.decision.stage, 'canRetry');
      expect(
        (jsonDecode(await file.readAsString()) as Map)['stage'],
        'canRetry',
      );
    },
  );
}
