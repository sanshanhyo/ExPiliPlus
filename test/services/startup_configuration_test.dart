import 'dart:convert';
import 'dart:io';

import 'package:ex_piliplus/services/startup_configuration.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  late Directory directory;
  late Box<dynamic> settings;
  late List<Box<dynamic>> preservedBoxes;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('startup-configuration-');
    Hive.init(directory.path);
    settings = await Hive.openBox('setting');
    preservedBoxes = await Future.wait([
      for (final name in [
        'account',
        'userInfo',
        'downloads',
        'historyWord',
        'watchProgress',
        'video',
        'localCache',
      ])
        Hive.openBox(name),
    ]);
    for (final box in preservedBoxes) {
      await box.put('fixture', {
        'id': 42,
        'items': ['retained', 7],
      });
    }
    await settings.putAll({
      SettingBoxKey.webdavPassword: 'fixture-password',
      SettingBoxKey.buvid: 'fixture-identity',
      SettingBoxKey.downloadPath: '/fixture/downloads',
      SettingBoxKey.enableBackgroundPlay: false,
      'future-unrelated-key': [3, 4],
    });
  });

  tearDown(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  Map<String, dynamic> unrelatedSettings() => {
    for (final entry in settings.toMap().entries)
      if (!StartupConfiguration.keys.contains(entry.key))
        entry.key as String: entry.value,
  };

  Future<void> expectPreserved(
    Map<String, dynamic> originalSettings,
    List<Map<dynamic, dynamic>> originalBoxes,
  ) async {
    expect(unrelatedSettings(), originalSettings);
    for (var i = 0; i < preservedBoxes.length; i++) {
      expect(preservedBoxes[i].toMap(), originalBoxes[i]);
    }
  }

  test(
    'restores only startup preferences and persists through reopening',
    () async {
      await settings.putAll({
        SettingBoxKey.uiScale: 1.25,
        SettingBoxKey.floatingNavBar: true,
        SettingBoxKey.navBarSort: [2, 0, 1],
        SettingBoxKey.defaultHomePage: 2,
      });
      final beforeSettings = unrelatedSettings();
      final beforeBoxes = preservedBoxes.map((b) => b.toMap()).toList();
      final snapshot = StartupConfiguration.capture(settings);
      // The journal round-trip must not lose key absence or integer identity.
      final decoded = jsonDecode(jsonEncode(snapshot)) as Map<String, dynamic>;
      await settings.putAll({
        SettingBoxKey.uiScale: 0.0,
        SettingBoxKey.dynamicColor: true,
        SettingBoxKey.navBarSort: [-1],
      });
      await StartupConfiguration.restore(settings, decoded);
      await expectPreserved(beforeSettings, beforeBoxes);
      expect(settings.get(SettingBoxKey.uiScale), 1.25);
      expect(settings.get(SettingBoxKey.navBarSort), [2, 0, 1]);
      expect(settings.containsKey(SettingBoxKey.dynamicColor), false);
      await settings.close();
      settings = await Hive.openBox('setting');
      expect(settings.get(SettingBoxKey.defaultHomePage), 2);
      expect(settings.get(SettingBoxKey.floatingNavBar), true);
      await expectPreserved(beforeSettings, beforeBoxes);
    },
  );

  test('first recovery without snapshot uses conservative defaults', () async {
    final beforeSettings = unrelatedSettings();
    final beforeBoxes = preservedBoxes.map((b) => b.toMap()).toList();
    await settings.putAll({
      SettingBoxKey.appFont: '/fixture/bad-font',
      SettingBoxKey.customColor: 999,
      SettingBoxKey.uiScale: 0.0,
      SettingBoxKey.dynamicColor: true,
      SettingBoxKey.navBarSort: [1],
    });
    await StartupConfiguration.restore(settings, null);
    expect(settings.get(SettingBoxKey.uiScale), 1.0);
    expect(settings.get(SettingBoxKey.dynamicColor), false);
    expect(settings.get(SettingBoxKey.floatingNavBar), false);
    expect(settings.containsKey(SettingBoxKey.appFont), false);
    expect(settings.containsKey(SettingBoxKey.customColor), false);
    expect(settings.containsKey(SettingBoxKey.navBarSort), false);
    await expectPreserved(beforeSettings, beforeBoxes);
  });

  test(
    'replaying a partial restoration converges without clearing other keys',
    () async {
      await settings.putAll({
        SettingBoxKey.uiScale: 1.5,
        SettingBoxKey.navBarSort: [2, 1],
      });
      final snapshot = StartupConfiguration.capture(settings);
      final beforeSettings = unrelatedSettings();
      final beforeBoxes = preservedBoxes.map((b) => b.toMap()).toList();
      // Simulate a process death after the deletion stage and only one put.
      await settings.deleteAll(StartupConfiguration.keys);
      await settings.put(SettingBoxKey.uiScale, 1.5);
      await settings.flush();
      await settings.close();
      settings = await Hive.openBox('setting');
      await StartupConfiguration.restore(settings, snapshot);
      final recovered = settings.toMap();
      await StartupConfiguration.restore(settings, snapshot);
      expect(settings.toMap(), recovered);
      expect(settings.get(SettingBoxKey.navBarSort), [2, 1]);
      await expectPreserved(beforeSettings, beforeBoxes);
    },
  );

  test(
    'capture detaches lists and excludes secrets and invalid values',
    () async {
      await settings.putAll({
        SettingBoxKey.navBarSort: [0, 1],
        SettingBoxKey.customColor: 999,
        SettingBoxKey.uiScale: 1,
        SettingBoxKey.defaultTextScale: double.nan,
        SettingBoxKey.tabBarSort: [0, 0],
      });
      final snapshot = StartupConfiguration.capture(settings);
      final values = snapshot['values'] as Map;
      expect(values.keys, [SettingBoxKey.navBarSort]);
      (values[SettingBoxKey.navBarSort] as List)[0] = 2;
      expect(settings.get(SettingBoxKey.navBarSort), [0, 1]);
      expect(() => jsonEncode(snapshot), returnsNormally);
    },
  );

  for (final snapshot in <Map<String, Object?>>[
    {'version': 999, 'values': <String, Object?>{}},
    {
      'version': 1,
      'values': {SettingBoxKey.uiScale: 0.0},
    },
    {
      'version': 1,
      'values': {SettingBoxKey.webdavPassword: 'attacker'},
    },
    {
      'version': 1,
      'values': {
        SettingBoxKey.navBarSort: [999],
      },
    },
  ]) {
    test('unusable snapshot falls back safely: $snapshot', () async {
      final beforeSettings = unrelatedSettings();
      final beforeBoxes = preservedBoxes.map((b) => b.toMap()).toList();
      await StartupConfiguration.restore(settings, snapshot);
      expect(settings.get(SettingBoxKey.uiScale), 1.0);
      await expectPreserved(beforeSettings, beforeBoxes);
    });
  }
}
