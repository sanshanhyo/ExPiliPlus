import 'dart:typed_data';

import 'package:ex_piliplus/plugin/pl_player/utils/playback_quality.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);

  test(
    'desktop standard profile never probes or writes cellular settings',
    () async {
      final current = await PlaybackQuality.resolve(
        networkAware: false,
        unmetered: () => throw StateError('unexpected network query'),
      );
      expect(current, PlaybackQuality.standard);
      expect(current.videoKey, SettingBoxKey.defaultVideoQa);
      expect(current.audioKey, SettingBoxKey.defaultAudioQa);
      expect(current.liveKey, SettingBoxKey.liveQuality);
    },
  );

  test(
    'metered video, audio and live preferences round-trip independently',
    () async {
      final wifi = await PlaybackQuality.resolve(
        networkAware: true,
        unmetered: () async => true,
      );
      final cellular = await PlaybackQuality.resolve(
        networkAware: true,
        unmetered: () async => false,
      );
      await GStorage.setting.putAll({
        wifi.videoKey: 120,
        wifi.audioKey: 30251,
        wifi.liveKey: 10000,
        cellular.videoKey: 64,
        cellular.audioKey: 30216,
        cellular.liveKey: 400,
      });
      expect((wifi.video, wifi.audio, wifi.live), (120, 30251, 10000));
      expect((cellular.video, cellular.audio, cellular.live), (64, 30216, 400));
    },
  );
}
