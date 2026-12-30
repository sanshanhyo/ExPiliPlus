import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as path;
import 'package:yuri/app/app_shutdown.dart';
import 'package:yuri/app/startup_pipeline.dart';
import 'package:yuri/app/storage_lifecycle.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/path_utils.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';

void main() {
  test(
    'stage names and ordering preserve the recovery journal contract',
    () async {
      final events = <String>[];
      await StartupPipeline(
        media: () => events.add('m'),
        storage: () => events.add('s'),
        font: () => events.add('f'),
        cache: () => events.add('c'),
        platform: () => events.add('p'),
        theme: () => events.add('t'),
        interface: () => events.add('i'),
      ).run(beforeStage: (stage) async => events.add(stage));
      expect(events, [
        'media',
        'm',
        'storage',
        's',
        'font',
        'f',
        'cache',
        'c',
        'platform',
        'p',
        'theme',
        't',
        'interface',
        'i',
      ]);
    },
  );

  test(
    'desktop reports the failing stage and never mounts a partial app',
    () async {
      final failure = StateError('platform');
      final failed = <StartupStage>[];
      void noop() {}
      final pipeline = StartupPipeline(
        media: noop,
        storage: noop,
        font: noop,
        cache: noop,
        platform: () => Future<void>.error(failure),
        theme: () => fail('unexpected theme'),
        interface: () => fail('unexpected mount'),
      );
      await expectLater(
        pipeline.run(onFailure: (stage, _, _) => failed.add(stage)),
        throwsA(same(failure)),
      );
      expect(failed, [StartupStage.platform]);
    },
  );

  test(
    'desktop retries only file failures once and leaves recovery to Android',
    () async {
      var calls = 0;
      Future<void> open() async {
        if (++calls == 1) throw const FileSystemException('locked');
      }

      await openStartupStorage(open, desktop: true, retryDelay: Duration.zero);
      expect(calls, 2);
      calls = 0;
      await expectLater(
        openStartupStorage(open, desktop: false),
        throwsA(isA<FileSystemException>()),
      );
      expect(calls, 1);
      calls = 0;
      await expectLater(
        openStartupStorage(() {
          calls++;
          return Future<void>.error(StateError('schema'));
        }, desktop: true),
        throwsStateError,
      );
      expect(calls, 1);
    },
  );

  test(
    'shutdown during startup waits for all handles and closes once',
    () async {
      final opened = Completer<void>();
      final events = <String>[];
      final lifecycle = StorageLifecycle(
        openBoxes: () async {
          await opened.future;
          events.add('opened');
        },
        closeBoxes: () async => events.add('closed'),
        compactBoxes: () async => throw StateError('optional'),
        flushBoxes: () async => events.add('flushed'),
        reportCleanupError: (_, _) => events.add('failed compaction'),
      );
      final pending = Future.wait([
        lifecycle.open(),
        lifecycle.open(),
        lifecycle.flush(),
        lifecycle.close(compact: true),
        lifecycle.close(),
        lifecycle.flush(),
      ]);
      expect(events, isEmpty);
      opened.complete();
      await pending;
      expect(events, [
        'opened',
        'flushed',
        'flushed',
        'failed compaction',
        'closed',
      ]);
    },
  );

  test(
    'shutdown callers share completion and service errors do not skip storage',
    () async {
      final service = Completer<void>();
      final events = <String>[];
      final shutdown = AppShutdown(
        stopServices: [
          () async => throw StateError('audio'),
          () => service.future,
        ],
        closeStorage: () async => events.add('storage'),
        report: (_, _) => events.add('error'),
      );
      final first = shutdown.run();
      expect(shutdown.run(), same(first));
      await Future<void>.delayed(Duration.zero);
      expect(events, ['error']);
      service.complete();
      await first;
      await shutdown.run();
      expect(events, ['error', 'storage']);
    },
  );

  test(
    'failed flush skips compaction but does not strand open files',
    () async {
      final events = <String>[];
      final lifecycle = StorageLifecycle(
        openBoxes: () async {},
        closeBoxes: () async => events.add('closed'),
        compactBoxes: () async => fail('must not compact after a failed flush'),
        flushBoxes: () async => throw StateError('write error'),
        reportCleanupError: (error, _) => events.add(error.toString()),
      );
      await lifecycle.open();
      await lifecycle.close(compact: true);
      expect(events, ['Bad state: write error', 'closed']);
    },
  );

  test('an unresponsive plugin cannot hold the storage lock', () async {
    final never = Completer<void>();
    final events = <String>[];
    await AppShutdown(
      stopServices: [() => never.future],
      serviceTimeout: Duration.zero,
      closeStorage: () async => events.add('storage'),
      report: (error, _) {
        expect(error, isA<TimeoutException>());
        events.add('timeout');
      },
    ).run();
    expect(events, ['timeout', 'storage']);
  });

  test(
    'partial Hive open rolls back siblings and reopens persisted data',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'yuri-lifecycle-',
      );
      appSupportDirPath = directory.path;
      addTearDown(() async {
        await GStorage.close();
        await Hive.close();
        await directory.delete(recursive: true);
      });
      Hive.init(path.join(directory.path, 'hive'));
      // Force a type mismatch on one box while all other boxes open normally.
      await Hive.openBox<String>('userInfo');
      await expectLater(GStorage.init(), throwsA(isA<HiveError>()));
      for (final name in [
        'account',
        'userInfo',
        'localCache',
        'historyWord',
        'video',
        'setting',
        'watchProgress',
      ]) {
        expect(Hive.isBoxOpen(name), isFalse, reason: name);
      }
      await GStorage.init();
      await GStorage.setting.put(SettingBoxKey.saveReply, false);
      await GStorage.watchProgress.put('123', 700);
      await GStorage.flush();
      expect(Pref.saveReply, isFalse);
      final previous = Accounts.account;
      await Future.wait([GStorage.close(compact: true), GStorage.close()]);
      expect(previous.isOpen, isFalse);
      await GStorage.init();
      expect(Accounts.account.isOpen, isTrue);
      expect(Pref.saveReply, isFalse);
      expect(GStorage.reply, isNull);
      expect(GStorage.watchProgress.get('123'), 700);
    },
  );
}
