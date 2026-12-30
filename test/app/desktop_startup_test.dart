import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/app/startup_pipeline.dart';

void main() {
  test(
    'desktop overlaps independent work only after storage is ready',
    () async {
      final events = <String>[];
      final storage = Completer<void>();
      final fonts = Completer<void>();
      final cache = Completer<void>();
      final theme = Completer<void>();
      Future<void> start(String name, Completer<void> gate) {
        events.add(name);
        return gate.future;
      }

      final boot = StartupPipeline(
        media: () => events.add('media'),
        storage: () => start('storage', storage),
        font: () => start('font', fonts),
        cache: () => start('cache', cache),
        theme: () => start('theme', theme),
        platform: () => events.add('platform'),
        interface: () => events.add('mount'),
      ).run(desktop: true);

      await Future<void>.delayed(Duration.zero);
      expect(events, ['media', 'storage']);
      storage.complete();
      await Future<void>.delayed(Duration.zero);
      expect(events, ['media', 'storage', 'font', 'cache', 'theme']);
      theme.complete();
      fonts.complete();
      await Future<void>.delayed(Duration.zero);
      expect(events, isNot(contains('platform')));
      cache.complete();
      await boot;
      expect(events.skip(5), ['platform', 'mount']);
    },
  );

  test(
    'failed desktop boot drains sibling work before storage cleanup',
    () async {
      final gate = Completer<void>();
      final failed = <StartupStage>[];
      final error = StateError('cache open');
      var drained = false;
      final boot =
          StartupPipeline(
                media: () {},
                storage: () {},
                font: () => gate.future,
                cache: () => throw error,
                theme: () {},
                platform: () => fail('services started before cache'),
                interface: () => fail('partial application mounted'),
              )
              .run(
                desktop: true,
                onFailure: (stage, _, _) => failed.add(stage),
              )
              .whenComplete(() => drained = true);

      final assertion = expectLater(boot, throwsA(same(error)));
      await Future<void>.delayed(Duration.zero);
      expect(failed, [StartupStage.cache]);
      expect(drained, isFalse);
      gate.complete();
      await assertion;
      expect(drained, isTrue);
    },
  );

  test(
    'journal keeps the same serial order even if desktop is requested',
    () async {
      final stages = <String>[];
      void noop() {}
      await StartupPipeline(
        media: noop,
        storage: noop,
        font: noop,
        cache: noop,
        platform: noop,
        theme: noop,
        interface: noop,
      ).run(desktop: true, beforeStage: (name) async => stages.add(name));
      expect(stages, StartupStage.values.map((stage) => stage.name));
    },
  );
}
