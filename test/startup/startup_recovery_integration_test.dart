import 'dart:io';

import 'package:ex_piliplus/pages/root/startup_recovery_page.dart';
import 'package:ex_piliplus/services/startup_journal.dart';
import 'package:ex_piliplus/services/startup_recovery.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

class _BrokenRoot extends StatelessWidget {
  const _BrokenRoot();
  @override
  Widget build(BuildContext context) =>
      throw StateError('synthetic root failure');
}

void main() {
  testWidgets(
    'root failure restores durable settings before the next process',
    (tester) async {
      await tester.runAsync(() async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        final directory = await Directory.systemTemp.createTemp('startup-e2e-');
        final journalFile = File('${directory.path}/startup.json');
        Hive.init(directory.path);
        var settings = await Hive.openBox<dynamic>('setting');
        final account = await Hive.openBox<dynamic>('account');
        final progress = await Hive.openBox<dynamic>('watchProgress');
        final downloads = File('${directory.path}/download.mp4');
        await settings.putAll({
          SettingBoxKey.uiScale: 1.25,
          SettingBoxKey.floatingNavBar: true,
          'unrelatedSetting': 'preserve',
        });
        await account.put('synthetic', {'uid': 12345, 'token': 'test-only'});
        await progress.put('100', 42);
        await downloads.writeAsBytes([1, 2, 3]);
        final controllers = <StartupRecoveryController>[];
        var restarts = 0;
        Future<StartupRecoveryController> start() async {
          final controller = StartupRecoveryController(
            journal: StartupJournal(journalFile),
            restartApp: () async {
              restarts++;
            },
            firstFrameRasterized: Future<void>.value(),
            stabilityWindow: const Duration(milliseconds: 10),
          );
          controllers.add(controller);
          await controller.begin('integration-build');
          await controller.settingsReady(settings);
          return controller;
        }

        Future<void> finishProcess(StartupRecoveryController controller) async {
          controller.dispose();
          // Real recovery waits for the old process to exit. Drain its queued
          // journal writes before this test starts another simulated process.
          await controller.journal.begin(buildId: 'integration-build');
        }

        Future<void> settleUntil(bool Function() predicate) async {
          for (var i = 0; i < 50 && !predicate(); i++) {
            await tester.pump();
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
          expect(predicate(), isTrue);
        }

        try {
          final healthy = await start();
          await tester.pumpWidget(
            StartupRecoveryHost(
              controller: healthy,
              child: MaterialApp(
                home: StartupReady(
                  controller: healthy,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          );
          await settleUntil(
            () => healthy.status.value == StartupRecoveryStatus.healthy,
          );
          await finishProcess(healthy);
          await tester.pumpWidget(const SizedBox.shrink());
          await settings.put(SettingBoxKey.uiScale, 1.7);
          final failed = await start();
          await tester.pumpWidget(
            StartupRecoveryHost(
              controller: failed,
              child: MaterialApp(
                home: StartupReady(
                  controller: failed,
                  child: const _BrokenRoot(),
                ),
              ),
            ),
          );
          expect(tester.takeException(), isA<StateError>());
          await settleUntil(() => restarts == 1);
          expect(failed.status.value, StartupRecoveryStatus.reopen);
          expect(settings.get(SettingBoxKey.uiScale), 1.25);
          await tester.pump();
          expect(find.text('Safe startup'), findsOneWidget);
          await tester.pumpWidget(const SizedBox.shrink());
          await finishProcess(failed);
          await settings.close();
          settings = await Hive.openBox<dynamic>('setting');
          final recovered = await start();
          expect(recovered.journal.decision.mode, StartupMode.recover);
          expect(settings.get(SettingBoxKey.uiScale), 1.25);
          await tester.pumpWidget(
            StartupRecoveryHost(
              controller: recovered,
              child: MaterialApp(
                home: StartupReady(
                  controller: recovered,
                  child: const Text('Home ready'),
                ),
              ),
            ),
          );
          await settleUntil(
            () => recovered.status.value == StartupRecoveryStatus.healthy,
          );
          expect(find.text('Home ready'), findsOneWidget);
          expect(restarts, 1);
          expect(settings.get('unrelatedSetting'), 'preserve');
          expect(account.get('synthetic'), {
            'uid': 12345,
            'token': 'test-only',
          });
          expect(progress.get('100'), 42);
          expect(await downloads.readAsBytes(), [1, 2, 3]);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          for (final controller in controllers) {
            await finishProcess(controller);
          }
          await Hive.close();
          await directory.delete(recursive: true);
        }
      });
    },
  );
}
