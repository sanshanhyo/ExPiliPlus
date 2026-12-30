import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:yuri/services/startup_configuration.dart';
import 'package:yuri/utils/storage_key.dart';

/// Purely diagnostic. Timing noise on CI must not mask functional failures.
/// Run in isolation with flutter test --no-pub -j 1 -r expanded.
void main() {
  test('startup snapshot microbenchmark', () async {
    final settings = await Hive.openBox<dynamic>(
      'p5-startup',
      bytes: Uint8List(0),
    );
    addTearDown(settings.close);
    await settings.putAll({
      SettingBoxKey.tabBarSort: [1, 0, 2],
      SettingBoxKey.navBarSort: [0, 1],
      SettingBoxKey.uiScale: 1.25,
      SettingBoxKey.useSideBar: true,
      SettingBoxKey.dynamicColor: false,
    });

    await _measure('snapshot', () async {
      var observed = 0;
      for (var i = 0; i < 2000; i++) {
        final snapshot = StartupConfiguration.capture(settings);
        observed += (snapshot['values'] as Map).length;
      }
      expect(observed, 10000);
    });
  });
}

Future<void> _measure(String name, Future<void> Function() operation) async {
  final samples = <int>[];
  for (var i = 0; i < 12; i++) {
    final clock = Stopwatch()..start();
    await operation();
    clock.stop();
    if (i >= 3) samples.add(clock.elapsedMicroseconds);
  }
  samples.sort();
  debugPrint('P5 $name: median ${samples[4]} us/2000, samples $samples');
}
