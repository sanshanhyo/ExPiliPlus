import 'dart:io';

import 'package:ex_piliplus/models/common/sponsor_block/segment_type.dart';
import 'package:ex_piliplus/models/common/sponsor_block/skip_type.dart';
import 'package:ex_piliplus/utils/settings_backup.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  test(
    'local detection keeps manual defaults independently of community preferences',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'smart-skip-settings-',
      );
      Hive.init(directory.path);
      final setting = await Hive.openBox<dynamic>('setting');
      GStorage.setting = setting;

      try {
        await setting.put(SettingBoxKey.blockSettings, [
          SkipType.alwaysSkip.index,
        ]);
        await setting.put(SettingBoxKey.enableSponsorBlock, true);

        expect(Pref.enableSponsorBlock, isTrue);
        expect(Pref.enableBiliSmartSkip, isFalse);
        expect(Pref.blockSettings.first.second, SkipType.alwaysSkip);
        expect(Pref.smartSkipSettings, hasLength(SegmentType.values.length));
        expect(
          Pref.smartSkipSettings.map((item) => item.second),
          everyElement(SkipType.skipManually),
        );

        await setting.putAll({
          SettingBoxKey.enableSponsorBlock: false,
          SettingBoxKey.enableBiliSmartSkip: true,
          SettingBoxKey.smartSkipSettings: [
            SkipType.skipOnce.index,
            -1,
            SkipType.values.length,
            'invalid',
          ],
        });
        expect(Pref.enableSponsorBlock, isFalse);
        expect(Pref.enableBiliSmartSkip, isTrue);
        expect(Pref.blockSettings.first.second, SkipType.alwaysSkip);
        expect(Pref.smartSkipSettings.first.second, SkipType.skipOnce);
        expect(
          Pref.smartSkipSettings.skip(1).map((item) => item.second),
          everyElement(SkipType.skipManually),
        );
      } finally {
        await setting.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test(
    'backups keep community preferences and migrate the local-only opt-in',
    () {
      const server = 'https://community.example';
      const communityUser = 'old-user';
      final original = {
        SettingBoxKey.blockServer: server,
        SettingBoxKey.blockUserID: communityUser,
        SettingBoxKey.blockTrack: true,
        SettingBoxKey.blockSettings: [SkipType.alwaysSkip.index],
        SettingBoxKey.enableSponsorBlock: true,
        SettingBoxKey.smartSkipSettings: [SkipType.skipManually.index],
      };

      final exported = SettingsBackup.prepareForExport(original);
      final imported = SettingsBackup.prepareForImport(exported);
      final legacy = SettingsBackup.prepareForImport(original);

      for (final result in [exported, imported, legacy]) {
        expect(result[SettingBoxKey.blockServers], [server]);
        expect(result[SettingBoxKey.blockUserID], communityUser);
        expect(result[SettingBoxKey.blockTrack], isTrue);
        expect(result[SettingBoxKey.blockSettings], [
          SkipType.alwaysSkip.index,
        ]);
        expect(result[SettingBoxKey.enableSponsorBlock], isFalse);
        expect(result[SettingBoxKey.enableBiliSmartSkip], isTrue);
        expect(result[SettingBoxKey.smartSkipSettings], [
          SkipType.skipManually.index,
        ]);
        expect(SettingsBackup.skipSourceUpgrade(result), isEmpty);
      }

      final explicitlyEnabled = {
        ...imported,
        SettingBoxKey.enableSponsorBlock: true,
        SettingBoxKey.enableBiliSmartSkip: false,
      };
      final restored = SettingsBackup.prepareForImport(
        SettingsBackup.prepareForExport(explicitlyEnabled),
      );
      expect(restored[SettingBoxKey.enableSponsorBlock], isTrue);
      expect(restored[SettingBoxKey.enableBiliSmartSkip], isFalse);
      expect(restored[SettingBoxKey.blockServers], [server]);
    },
  );
}
