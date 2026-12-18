import 'dart:convert' show jsonEncode;
import 'dart:io';

import 'package:ex_piliplus/utils/settings_backup.dart';
import 'package:ex_piliplus/utils/set_int_adapter.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/models/common/comment_plus_one_mode.dart';
import 'package:ex_piliplus/models/common/app_language.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  group('SettingsBackup', () {
    test(
      'migrates an enabled local-only preview without opting into requests',
      () {
        final source = {
          SettingBoxKey.enableSponsorBlock: true,
          SettingBoxKey.smartSkipSettings: [1, 2],
          SettingBoxKey.blockServer: 'https://old.example',
          SettingBoxKey.blockLimit: 3.5,
          SettingBoxKey.blockColor: ['123456'],
          SettingBoxKey.blockToast: false,
        };
        final imported = SettingsBackup.prepareForImport(source);

        expect(imported[SettingBoxKey.enableSponsorBlock], isFalse);
        expect(imported[SettingBoxKey.enableBiliSmartSkip], isTrue);
        expect(imported[SettingBoxKey.blockServers], ['https://old.example']);
        expect(imported[SettingBoxKey.smartSkipSettings], [1, 2]);
        expect(imported[SettingBoxKey.smartSkipLimit], 3.5);
        expect(imported[SettingBoxKey.smartSkipColor], ['123456']);
        expect(imported[SettingBoxKey.smartSkipToast], isFalse);
        expect(SettingsBackup.skipSourceUpgrade(imported), isEmpty);
      },
    );

    test(
      'legacy community settings keep their configured server and opt-in',
      () {
        final imported = SettingsBackup.prepareForImport({
          SettingBoxKey.enableSponsorBlock: true,
          SettingBoxKey.blockServer: 'https://community.example',
          SettingBoxKey.blockSettings: [2, 1],
        });

        expect(imported[SettingBoxKey.enableSponsorBlock], isTrue);
        expect(imported[SettingBoxKey.enableBiliSmartSkip], isFalse);
        expect(imported[SettingBoxKey.blockServers], [
          'https://community.example',
        ]);
        expect(imported[SettingBoxKey.blockSettings], [2, 1]);
      },
    );

    test('an ambiguous legacy opt-in only enables the local engine', () {
      final imported = SettingsBackup.prepareForImport({
        SettingBoxKey.enableSponsorBlock: true,
      });
      expect(imported[SettingBoxKey.enableSponsorBlock], isFalse);
      expect(imported[SettingBoxKey.enableBiliSmartSkip], isTrue);
    });

    test('an explicit pair of opt-ins and preview settings round-trip', () {
      final settings = {
        SettingBoxKey.enableSponsorBlock: true,
        SettingBoxKey.enableBiliSmartSkip: false,
        SettingBoxKey.smartSkipSettings: [1, 2],
        SettingBoxKey.smartSkipToast: false,
        SettingBoxKey.replyFollowedUploaderMids: [20, 10],
        SettingBoxKey.minUpFollowerCountForRecommend: 320,
      };
      final exported = SettingsBackup.prepareExPiliPlusForExport(
        settings,
        const {},
      );
      final imported = SettingsBackup.prepareForImport(
        const {},
        exPiliPlus: exported,
      );
      expect(imported[SettingBoxKey.enableSponsorBlock], isTrue);
      expect(imported[SettingBoxKey.enableBiliSmartSkip], isFalse);
      expect(imported[SettingBoxKey.smartSkipSettings], [1, 2]);
      expect(imported[SettingBoxKey.smartSkipToast], isFalse);
      expect(imported[SettingBoxKey.replyFollowedUploaderMids], [10, 20]);
      expect(imported[SettingBoxKey.minUpFollowerCountForRecommend], 320);
    });

    test(
      'comment author filters round-trip through the ExPiliplus section',
      () {
        const usernameKeywords = '4|test.user|测试';
        final exported = SettingsBackup.prepareExPiliPlusForExport(
          {
            SettingBoxKey.replyUsernameFilter: false,
            SettingBoxKey.replyUsernameFilterList: usernameKeywords,
            SettingBoxKey.replyUidLengthLimit: 12,
            SettingBoxKey.replyMinLevel: 3,
          },
          const {},
        );

        expect(exported[SettingBoxKey.replyUsernameFilter], isTrue);
        expect(
          exported[SettingBoxKey.replyUsernameFilterList],
          usernameKeywords,
        );
        expect(exported[SettingBoxKey.replyUidLengthLimit], 12);
        expect(exported[SettingBoxKey.replyMinLevel], 3);
        expect(() => jsonEncode(exported), returnsNormally);

        final imported = SettingsBackup.prepareForImport(
          {
            SettingBoxKey.replyUsernameFilter: false,
            SettingBoxKey.replyUsernameFilterList: 'older filter',
            SettingBoxKey.replyUidLengthLimit: 0,
          },
          exPiliPlus: exported,
        );
        expect(imported[SettingBoxKey.replyUsernameFilter], isTrue);
        expect(
          imported[SettingBoxKey.replyUsernameFilterList],
          usernameKeywords,
        );
        expect(imported[SettingBoxKey.replyUidLengthLimit], 12);
        expect(imported[SettingBoxKey.replyMinLevel], 3);
      },
    );

    test('exports disabled defaults for unused comment author filters', () {
      final setting = SettingsBackup.prepareForExport(const {});
      final exPiliPlus = SettingsBackup.prepareExPiliPlusForExport(
        const {},
        const {},
      );

      for (final exported in [setting, exPiliPlus]) {
        expect(exported[SettingBoxKey.replyUsernameFilter], isFalse);
        expect(exported[SettingBoxKey.replyUsernameFilterList], isEmpty);
        expect(exported[SettingBoxKey.replyUidLengthLimit], 0);
        expect(exported[SettingBoxKey.replyMinLevel], 0);
      }
    });

    test('empty username terms disable filtering in older backup readers', () {
      for (final terms in ['', ' |  | ']) {
        final exported = SettingsBackup.prepareExPiliPlusForExport(
          {
            SettingBoxKey.replyUsernameFilter: true,
            SettingBoxKey.replyUsernameFilterList: terms,
          },
          const {},
        );

        expect(exported[SettingBoxKey.replyUsernameFilter], isFalse);
        expect(exported[SettingBoxKey.replyUsernameFilterList], terms);
      }
    });

    test('legacy backup retains username terms even when its flag was off', () {
      final imported = SettingsBackup.prepareForImport(
        const {},
        exPiliPlus: {
          SettingBoxKey.replyUsernameFilter: false,
          SettingBoxKey.replyUsernameFilterList: 'blocked|测试',
        },
      );

      expect(imported[SettingBoxKey.replyUsernameFilterList], 'blocked|测试');
    });

    test(
      'comment +1 mode and uploader allow-list round-trip independently',
      () {
        final exported = SettingsBackup.prepareExPiliPlusForExport(
          {
            SettingBoxKey.commentPlusOneMode:
                CommentPlusOneMode.selectedUploaders.index,
          },
          {
            LocalCacheKey.blackMids: <int>{999},
            LocalCacheKey.dynamicBannedMids: <int>{888},
            LocalCacheKey.commentPlusOneUpMids: <int>[1002, 1001, 1002],
          },
        );

        expect(
          exported[SettingBoxKey.commentPlusOneMode],
          CommentPlusOneMode.selectedUploaders.index,
        );
        expect(exported[LocalCacheKey.commentPlusOneUpMids], [1001, 1002]);
        expect(exported[LocalCacheKey.dynamicBannedMids], [888]);
        expect(exported.containsKey(LocalCacheKey.blackMids), isFalse);

        final importedSetting = SettingsBackup.prepareForImport(
          const {},
          exPiliPlus: exported,
        );
        final importedCache =
            SettingsBackup.prepareExPiliPlusLocalCacheForImport(
              exported,
            );
        expect(
          CommentPlusOneMode.fromStorage(
            importedSetting[SettingBoxKey.commentPlusOneMode],
          ),
          CommentPlusOneMode.selectedUploaders,
        );
        expect(importedCache[LocalCacheKey.commentPlusOneUpMids], {1001, 1002});
        expect(
          SettingsBackup.prepareExPiliPlusLocalCacheForImport(
            const {},
          )[LocalCacheKey.commentPlusOneUpMids],
          isEmpty,
        );
      },
    );

    test('exports all ExPiliplus settings and dynamic block data', () {
      final result = SettingsBackup.prepareExPiliPlusForExport(
        {
          SettingBoxKey.appLanguage:
              AppLanguage.traditionalChinese.storageValue,
          SettingBoxKey.enablePermanentDynamicBlock: true,
          SettingBoxKey.customThemeColor: 0xFF123456,
          SettingBoxKey.showRandomVideoButton: true,
          SettingBoxKey.showHomeSearchButton: true,
          SettingBoxKey.autoLikeOpenedVideo: true,
          SettingBoxKey.showFsGifBtn: false,
        },
        {
          LocalCacheKey.dynamicBannedMids: <int>{1002, 1001},
          LocalCacheKey.dynamicBannedUpList: [
            {
              'mid': 1001,
              'name': 'First uploader',
              'face': 'https://example.com/first.jpg',
            },
            {'mid': 1002, 'name': 'Second uploader', 'face': null},
          ],
        },
      );

      expect(
        result[SettingBoxKey.appLanguage],
        AppLanguage.traditionalChinese.storageValue,
      );
      expect(result[SettingBoxKey.enablePermanentDynamicBlock], isTrue);
      expect(result[SettingBoxKey.customThemeColor], 0xFF123456);
      expect(result[SettingBoxKey.showRandomVideoButton], isTrue);
      expect(result[SettingBoxKey.showHomeSearchButton], isTrue);
      expect(result[SettingBoxKey.autoLikeOpenedVideo], isTrue);
      expect(result[SettingBoxKey.showFsGifBtn], isFalse);
      expect(result[LocalCacheKey.dynamicBannedMids], [1001, 1002]);
      expect(
        result[LocalCacheKey.dynamicBannedUpList],
        hasLength(2),
      );
      expect(() => jsonEncode(result), returnsNormally);
    });

    test('imports ExPiliplus settings and dynamic block data', () {
      final exPiliPlus = {
        SettingBoxKey.appLanguage: AppLanguage.english.storageValue,
        SettingBoxKey.enablePermanentDynamicBlock: true,
        SettingBoxKey.customThemeColor: 0xFFABCDEF,
        SettingBoxKey.showRandomVideoButton: true,
        SettingBoxKey.showHomeSearchButton: true,
        SettingBoxKey.autoLikeOpenedVideo: true,
        SettingBoxKey.showFsGifBtn: false,
        LocalCacheKey.dynamicBannedMids: [1001],
        LocalCacheKey.dynamicBannedUpList: [
          {'mid': 1001, 'name': 'Uploader', 'face': null},
        ],
      };
      final setting = SettingsBackup.prepareForImport(
        const {},
        exPiliPlus: exPiliPlus,
      );
      final localCache = SettingsBackup.prepareExPiliPlusLocalCacheForImport(
        exPiliPlus,
      );

      expect(
        setting[SettingBoxKey.appLanguage],
        AppLanguage.english.storageValue,
      );
      expect(setting[SettingBoxKey.enablePermanentDynamicBlock], isTrue);
      expect(setting[SettingBoxKey.customThemeColor], 0xFFABCDEF);
      expect(setting[SettingBoxKey.showRandomVideoButton], isTrue);
      expect(setting[SettingBoxKey.showHomeSearchButton], isTrue);
      expect(setting[SettingBoxKey.autoLikeOpenedVideo], isTrue);
      expect(setting[SettingBoxKey.showFsGifBtn], isFalse);
      expect(localCache[LocalCacheKey.dynamicBannedMids], <int>{1001});
      expect(
        localCache[LocalCacheKey.dynamicBannedUpList],
        [
          {'mid': 1001, 'name': 'Uploader', 'face': null},
        ],
      );
    });

    test('always exports the custom theme color field', () {
      final result = SettingsBackup.prepareForExport({
        SettingBoxKey.customColor: 12,
      });

      expect(result, contains(SettingBoxKey.customThemeColor));
      expect(result[SettingBoxKey.customThemeColor], isNull);
      expect(result[SettingBoxKey.customColor], 12);
      expect(
        result[SettingBoxKey.appLanguage],
        AppLanguage.simplifiedChinese.storageValue,
      );
      expect(result[SettingBoxKey.enablePermanentDynamicBlock], isFalse);
      expect(result[SettingBoxKey.showRandomVideoButton], isFalse);
      expect(result[SettingBoxKey.showHomeSearchButton], isFalse);
      expect(result[SettingBoxKey.autoLikeOpenedVideo], isFalse);
      expect(result[SettingBoxKey.showFsGifBtn], isTrue);
    });

    test('preserves an enabled custom theme color', () {
      const color = 0xFF123456;
      final result = SettingsBackup.prepareForExport({
        SettingBoxKey.customThemeColor: color,
      });

      expect(result[SettingBoxKey.customThemeColor], color);
    });

    test('old backups without the field fall back to default green', () {
      final result = SettingsBackup.prepareForImport({
        SettingBoxKey.customColor: 12,
        SettingBoxKey.dynamicColor: true,
      });

      expect(
        result[SettingBoxKey.customColor],
        SettingsBackup.defaultThemeColorIndex,
      );
      expect(result[SettingBoxKey.dynamicColor], isFalse);
      expect(result, isNot(contains(SettingBoxKey.customThemeColor)));
    });

    test('new backups with a null field preserve the selected preset', () {
      final result = SettingsBackup.prepareForImport({
        SettingBoxKey.customThemeColor: null,
        SettingBoxKey.customColor: 12,
        SettingBoxKey.dynamicColor: false,
      });

      expect(result[SettingBoxKey.customColor], 12);
      expect(result[SettingBoxKey.dynamicColor], isFalse);
      expect(result, isNot(contains(SettingBoxKey.customThemeColor)));
    });

    test('restores a valid custom theme color', () {
      const color = 0xFFABCDEF;
      final result = SettingsBackup.prepareForImport({
        SettingBoxKey.customThemeColor: color,
        SettingBoxKey.dynamicColor: false,
      });

      expect(result[SettingBoxKey.customThemeColor], color);
      expect(result[SettingBoxKey.dynamicColor], isFalse);
    });

    test(
      'preserves language and defaults old backups to simplified Chinese',
      () {
        final english = SettingsBackup.prepareForImport({
          SettingBoxKey.appLanguage: AppLanguage.english.storageValue,
          SettingBoxKey.customThemeColor: null,
        });
        final legacy = SettingsBackup.prepareForImport({
          SettingBoxKey.customThemeColor: null,
        });

        expect(
          english[SettingBoxKey.appLanguage],
          AppLanguage.english.storageValue,
        );
        expect(
          legacy[SettingBoxKey.appLanguage],
          AppLanguage.simplifiedChinese.storageValue,
        );
      },
    );
  });

  test(
    'separate uploader allow-lists survive reopening local storage',
    () async {
      final tempDir = Directory.systemTemp.createTempSync(
        'dynamic-author-filter-test-',
      );
      Hive.init(tempDir.path);
      if (!Hive.isAdapterRegistered(11)) {
        Hive.registerAdapter(SetIntAdapter());
      }
      var localCache = await Hive.openBox<dynamic>('localCache');
      final setting = await Hive.openBox<dynamic>('setting');
      GStorage.localCache = localCache;
      GStorage.setting = setting;

      try {
        expect(Pref.enablePermanentDynamicBlock, isFalse);
        expect(Pref.commentPlusOneMode, CommentPlusOneMode.disabled);
        await localCache.put(LocalCacheKey.blackMids, <int>{9999});
        await Pref.setCommentPlusOneMode(CommentPlusOneMode.selectedUploaders);
        await Pref.setCommentPlusOneUpMids({3003});

        await Pref.setDynamicAuthorPermanentlyBlocked(
          1001,
          true,
          name: 'First uploader',
        );
        await Pref.setDynamicAuthorPermanentlyBlocked(
          1002,
          true,
          name: 'Second uploader',
          face: 'https://example.com/avatar.jpg',
        );
        await Pref.setDynamicAuthorPermanentlyBlocked(1001, false);

        expect(Pref.dynamicBannedMids, {1002});
        expect(Pref.dynamicBannedUps.single.name, 'Second uploader');
        expect(
          Pref.dynamicBannedUps.single.face,
          'https://example.com/avatar.jpg',
        );

        await localCache.close();
        localCache = await Hive.openBox<dynamic>('localCache');

        expect(
          Set<int>.from(localCache.get(LocalCacheKey.dynamicBannedMids) as Set),
          {1002},
        );
        expect(
          (localCache.get(LocalCacheKey.dynamicBannedUpList) as List).single,
          containsPair('name', 'Second uploader'),
        );
        expect(localCache.get(LocalCacheKey.commentPlusOneUpMids), {3003});
        expect(localCache.get(LocalCacheKey.dynamicBannedMids), {1002});
        expect(localCache.get(LocalCacheKey.blackMids), {9999});
        expect(
          setting.get(SettingBoxKey.commentPlusOneMode),
          CommentPlusOneMode.selectedUploaders.index,
        );
      } finally {
        await localCache.close();
        await setting.close();
        await tempDir.delete(recursive: true);
      }
    },
  );
}
