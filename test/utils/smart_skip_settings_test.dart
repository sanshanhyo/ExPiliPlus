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
    'new local detection starts manually and ignores legacy actions',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'smart-skip-settings-',
      );
      Hive.init(directory.path);
      final setting = await Hive.openBox<dynamic>('setting');
      GStorage.setting = setting;

      try {
        await setting.put('blockSettings', [SkipType.alwaysSkip.index]);
        await setting.put(SettingBoxKey.enableSponsorBlock, true);

        expect(Pref.enableSponsorBlock, isTrue);
        expect(Pref.blockSettings, hasLength(SegmentType.values.length));
        expect(
          Pref.blockSettings.map((item) => item.second),
          everyElement(SkipType.skipManually),
        );

        await setting.put(SettingBoxKey.smartSkipSettings, [
          SkipType.skipOnce.index,
          -1,
          SkipType.values.length,
          'invalid',
        ]);
        expect(Pref.blockSettings.first.second, SkipType.skipOnce);
        expect(
          Pref.blockSettings.skip(1).map((item) => item.second),
          everyElement(SkipType.skipManually),
        );
      } finally {
        await setting.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test('backups retire service identity and preserve local skip choices', () {
    final original = {
      'blockServer': 'https://example.com',
      'blockUserID': 'old-user',
      'blockTrack': true,
      'blockSettings': [SkipType.alwaysSkip.index],
      SettingBoxKey.enableSponsorBlock: true,
      SettingBoxKey.smartSkipSettings: [SkipType.skipManually.index],
    };

    final exported = SettingsBackup.prepareForExport(original);
    final imported = SettingsBackup.prepareForImport(exported);
    final legacy = SettingsBackup.prepareForImport(original);

    for (final result in [exported, imported, legacy]) {
      expect(result, isNot(contains('blockServer')));
      expect(result, isNot(contains('blockUserID')));
      expect(result, isNot(contains('blockTrack')));
      expect(result, isNot(contains('blockSettings')));
      expect(result[SettingBoxKey.enableSponsorBlock], isTrue);
      expect(result[SettingBoxKey.smartSkipSettings], [
        SkipType.skipManually.index,
      ]);
    }
  });
}
