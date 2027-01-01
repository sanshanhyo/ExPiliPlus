import 'dart:convert';
import 'dart:typed_data';

import 'package:yuri/app/storage_lifecycle.dart';
import 'package:yuri/models/model_owner.dart';
import 'package:yuri/services/logger.dart';
import 'package:yuri/services/release_upgrade.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/models/user/danmaku_rule_adapter.dart';
import 'package:yuri/models/user/info.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/accounts/account_adapter.dart';
import 'package:yuri/utils/accounts/account_type_adapter.dart';
import 'package:yuri/utils/accounts/cookie_jar_adapter.dart';
import 'package:yuri/utils/path_utils.dart';
import 'package:yuri/utils/set_int_adapter.dart';
import 'package:yuri/utils/settings_backup.dart';
import 'package:yuri/utils/settings_import.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:yuri/utils/utils.dart';
import 'package:hive_ce/hive.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:path/path.dart' as path;

abstract final class GStorage {
  static final importRevision = ValueNotifier(0);
  static late Box<UserInfoData> userInfo;
  static late Box<dynamic> historyWord;
  static late Box<dynamic> localCache;
  static late Box<dynamic> setting;
  static late Box<dynamic> video;
  static late Box<int> watchProgress;
  static Box<Uint8List>? reply;

  static final _lifecycle = StorageLifecycle(
    openBoxes: _open,
    closeBoxes: () async {
      // The Hive registry also contains successful siblings of a failed open.
      // Reading late fields here would mask the original failure.
      await Hive.close();
      reply = null;
      _importer = null;
    },
    flushBoxes: Hive.flush,
    compactBoxes: compact,
    reportCleanupError: (error, stack) => LoggerUtils.reportWarning(
      'Storage cleanup failed',
      error: error,
      stackTrace: stack,
    ),
  );

  static Future<void> init() => _lifecycle.open();
  static Future<void> flush() => _lifecycle.flush();

  static Future<void> _open() => ReleaseUpgrade.run(
    appSupportDirPath,
    open: _openBoxes,
    close: Hive.close,
  );

  static Future<bool> _openBoxes(bool strict) async {
    Hive.init(path.join(appSupportDirPath, 'hive'));
    regAdapter();

    await Future.wait([
      // 登录用户信息
      Hive.openBox<UserInfoData>(
        'userInfo',
        crashRecovery: !strict,
        compactionStrategy: (int entries, int deletedEntries) {
          return deletedEntries > 2;
        },
      ).then((res) => userInfo = res),
      // 本地缓存
      Hive.openBox(
        'localCache',
        crashRecovery: !strict,
        compactionStrategy: (int entries, int deletedEntries) {
          return deletedEntries > 4;
        },
      ).then((res) => localCache = res),
      // 设置
      Hive.openBox(
        'setting',
        crashRecovery: !strict,
      ).then((res) => setting = res),
      // 搜索历史
      Hive.openBox(
        'historyWord',
        crashRecovery: !strict,
        compactionStrategy: (int entries, int deletedEntries) {
          return deletedEntries > 10;
        },
      ).then((res) => historyWord = res),
      // 视频设置
      Hive.openBox('video', crashRecovery: !strict).then((res) => video = res),
      Accounts.init(crashRecovery: !strict),
      Hive.openBox<int>(
        'watchProgress',
        crashRecovery: !strict,
        keyComparator: _intStrDescKeyComparator,
        compactionStrategy: (entries, deletedEntries) {
          return deletedEntries > 4;
        },
      ).then((res) => watchProgress = res),
    ]);

    reply = Pref.saveReply ? await openReplyBox(crashRecovery: !strict) : null;
    // v1.0.3 persisted two independent choices. Do not infer a local-only
    // preview from the absence of a custom SponsorBlock server on that build.
    final onboarded = Pref.onboardingVersion > 0;
    final before = setting.toMap();
    final skipUpgrade = SettingsBackup.skipSourceUpgrade(
      before,
      installedRelease: onboarded,
      hasLegacyDesktopSettings: localCache.containsKey(
        LocalCacheKey.desktopLastSettingsCategory,
      ),
    );
    if (skipUpgrade.isNotEmpty) {
      await setting.putAll(skipUpgrade);
      await setting.flush();
      if (strict &&
          !{...before, ...skipUpgrade}.entries.every(
            (e) => setting.containsKey(e.key) && setting.get(e.key) == e.value,
          )) {
        throw StateError('Upgrade settings verification failed');
      }
    }
    return onboarded;
  }

  static Future<Box<Uint8List>> openReplyBox({bool crashRecovery = true}) =>
      Hive.openBox<Uint8List>(
        'reply',
        crashRecovery: crashRecovery,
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

  static SettingsImporter? _importer;
  static SettingsImporter get _settingsImporter =>
      _importer ??= SettingsImporter(setting, video, localCache);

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
    if (plan.settings != null) StudioLayout.attach(setting);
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
    void register<T>(TypeAdapter<T> adapter) {
      if (!Hive.isAdapterRegistered(adapter.typeId)) {
        Hive.registerAdapter<T>(adapter);
      }
    }

    register(OwnerAdapter());
    register(UserInfoDataAdapter());
    register(LevelInfoAdapter());
    register(BiliCookieJarAdapter());
    register(LoginAccountAdapter());
    register(AccountTypeAdapter());
    register(SetIntAdapter());
    register(RuleFilterAdapter());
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

  static Future<void> close({bool compact = false}) =>
      _lifecycle.close(compact: compact);

  static Future<List<void>> clear() async {
    await ReleaseUpgrade.acknowledgeWelcome();
    await LuaService.instance.clearAll();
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
