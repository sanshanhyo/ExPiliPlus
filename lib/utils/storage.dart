import 'dart:convert';
import 'dart:typed_data';

import 'package:ex_piliplus/models/model_owner.dart';
import 'package:ex_piliplus/models/user/danmaku_rule_adapter.dart';
import 'package:ex_piliplus/models/user/info.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account_adapter.dart';
import 'package:ex_piliplus/utils/accounts/account_type_adapter.dart';
import 'package:ex_piliplus/utils/accounts/cookie_jar_adapter.dart';
import 'package:ex_piliplus/utils/path_utils.dart';
import 'package:ex_piliplus/utils/set_int_adapter.dart';
import 'package:ex_piliplus/utils/settings_backup.dart';
import 'package:ex_piliplus/utils/settings_import.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:hive_ce/hive.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:path/path.dart' as path;

abstract final class GStorage {
  static final importRevision = ValueNotifier(0);
  static late final Box<UserInfoData> userInfo;
  static late final Box<dynamic> historyWord;
  static late final Box<dynamic> localCache;
  static late final Box<dynamic> setting;
  static late final Box<dynamic> video;
  static late final Box<int> watchProgress;
  static Box<Uint8List>? reply;

  static Future<void> init() async {
    Hive.init(path.join(appSupportDirPath, 'hive'));
    regAdapter();

    await Future.wait([
      // 登录用户信息
      Hive.openBox<UserInfoData>(
        'userInfo',
        compactionStrategy: (int entries, int deletedEntries) {
          return deletedEntries > 2;
        },
      ).then((res) => userInfo = res),
      // 本地缓存
      Hive.openBox(
        'localCache',
        compactionStrategy: (int entries, int deletedEntries) {
          return deletedEntries > 4;
        },
      ).then((res) => localCache = res),
      // 设置
      Hive.openBox('setting').then((res) => setting = res),
      // 搜索历史
      Hive.openBox(
        'historyWord',
        compactionStrategy: (int entries, int deletedEntries) {
          return deletedEntries > 10;
        },
      ).then((res) => historyWord = res),
      // 视频设置
      Hive.openBox('video').then((res) => video = res),
      Accounts.init(),
      Hive.openBox<int>(
        'watchProgress',
        keyComparator: _intStrDescKeyComparator,
        compactionStrategy: (entries, deletedEntries) {
          return deletedEntries > 4;
        },
      ).then((res) => watchProgress = res),
    ]);

    final skipUpgrade = SettingsBackup.skipSourceUpgrade(
      setting.toMap(),
      hasLegacyDesktopSettings: localCache.containsKey(
        LocalCacheKey.desktopLastSettingsCategory,
      ),
    );
    if (skipUpgrade.isNotEmpty) await setting.putAll(skipUpgrade);

    reply = Pref.saveReply ? await openReplyBox() : null;
  }

  static Future<Box<Uint8List>> openReplyBox() => Hive.openBox<Uint8List>(
    'reply',
    keyComparator: _intStrDescKeyComparator,
    compactionStrategy: (entries, deletedEntries) => deletedEntries > 10,
  );

  static String exportAllSettings() {
    final settingData = setting.toMap();
    return Utils.jsonEncoder.convert({
      SettingsImportPlan.versionKey: SettingsImportPlan.version,
      setting.name: SettingsBackup.prepareForExport(settingData),
      video.name: video.toMap(),
      SettingsBackup.exPiliPlusSection:
          SettingsBackup.prepareExPiliPlusForExport(
            settingData,
            localCache.toMap(),
          ),
    });
  }

  static final _settingsImporter = SettingsImporter(setting, video, localCache);

  static SettingsImportPlan prepareSettingsImport(
    Map<String, dynamic> data, {
    bool archive = false,
  }) => SettingsImportPlan.parse(
    data,
    settingsKey: setting.name,
    videoKey: video.name,
    archive: archive,
  );

  static Future<void> applySettingsImport(SettingsImportPlan plan) async {
    await _settingsImporter.apply(plan);
    // Never notify observers while another section can still fail.
    importRevision.value++;
    Pref.commentPlusOneSettingsRevision.value++;
  }

  static Future<void> importAllSettings(String data) async {
    final json = jsonDecode(data);
    if (json is! Map<String, dynamic>) {
      throw const FormatException('Settings must be an object');
    }
    await importAllJsonSettings(json);
  }

  static Future<void> importAllJsonSettings(Map<String, dynamic> map) async {
    await applySettingsImport(prepareSettingsImport(map));
  }

  static void regAdapter() {
    Hive
      ..registerAdapter(OwnerAdapter())
      ..registerAdapter(UserInfoDataAdapter())
      ..registerAdapter(LevelInfoAdapter())
      ..registerAdapter(BiliCookieJarAdapter())
      ..registerAdapter(LoginAccountAdapter())
      ..registerAdapter(AccountTypeAdapter())
      ..registerAdapter(SetIntAdapter())
      ..registerAdapter(RuleFilterAdapter());
  }

  static Future<List<void>> compact() {
    return Future.wait([
      userInfo.compact(),
      historyWord.compact(),
      localCache.compact(),
      setting.compact(),
      video.compact(),
      Accounts.account.compact(),
      watchProgress.compact(),
      ?reply?.compact(),
    ]);
  }

  static Future<List<void>> close() {
    return Future.wait([
      userInfo.close(),
      historyWord.close(),
      localCache.close(),
      setting.close(),
      video.close(),
      Accounts.account.close(),
      watchProgress.close(),
      ?reply?.close(),
    ]);
  }

  static Future<List<void>> clear() {
    return Future.wait([
      userInfo.clear(),
      historyWord.clear(),
      localCache.clear(),
      setting.clear(),
      video.clear(),
      Accounts.clear(),
      watchProgress.clear(),
      ?reply?.clear(),
    ]);
  }

  static int _intStrDescKeyComparator(dynamic k1, dynamic k2) {
    if (k1 is int) {
      if (k2 is int) {
        return k2.compareTo(k1);
      } else {
        return -1;
      }
    } else if (k2 is String) {
      final lenCompare = k2.length.compareTo((k1 as String).length);
      if (lenCompare == 0) {
        return k2.compareTo(k1);
      } else {
        return lenCompare;
      }
    } else {
      return 1;
    }
  }
}
