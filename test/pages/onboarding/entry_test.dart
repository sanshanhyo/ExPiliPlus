import 'dart:io';

import 'package:ex_piliplus/pages/onboarding/entry.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/path_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;
  late Map<dynamic, dynamic> startupDefaults;

  setUpAll(() async {
    temp = await Directory.systemTemp.createTemp('expiliplus-setup-test-');
    appSupportDirPath = temp.path;
    await GStorage.init();
    startupDefaults = GStorage.setting.toMap();
  });

  setUp(() async {
    await Future.wait([
      GStorage.localCache.clear(),
      GStorage.setting.clear(),
      GStorage.video.clear(),
      GStorage.historyWord.clear(),
      GStorage.watchProgress.clear(),
      Accounts.account.clear(),
    ]);
    await GStorage.setting.putAll(startupDefaults);
  });

  tearDownAll(() async {
    await Hive.close();
    await temp.delete(recursive: true);
  });

  test(
    'first run survives startup migrations and an interrupted setup',
    () async {
      expect(
        startupDefaults,
        contains(SettingBoxKey.skipSourceSettingsVersion),
      );
      await OnboardingEntry.prepare();
      expect(OnboardingEntry.shouldShow, isTrue);

      expect(Pref.enableSponsorBlock, isTrue);
      expect(Pref.enableBiliSmartSkip, isFalse);
      await GStorage.setting.put(SettingBoxKey.enableSponsorBlock, false);
      await GStorage.setting.put(SettingBoxKey.appLanguage, 'en');
      await GStorage.localCache.put(LocalCacheKey.timeStamp, 42);
      await OnboardingEntry.prepare();
      expect(OnboardingEntry.shouldShow, isTrue);

      await OnboardingEntry.complete();
      await OnboardingEntry.prepare();
      expect(OnboardingEntry.shouldShow, isFalse);
      expect(Pref.enableSponsorBlock, isFalse);
      expect(GStorage.setting.get(SettingBoxKey.appLanguage), 'en');
      expect(GStorage.localCache.get(LocalCacheKey.timeStamp), 42);
    },
  );

  test(
    'upgrade and replay preserve prior and future completion markers',
    () async {
      for (final previous in [1, 99]) {
        await GStorage.localCache.put(
          LocalCacheKey.onboardingVersion,
          previous,
        );
        await OnboardingEntry.prepare();
        expect(OnboardingEntry.shouldShow, isFalse);
        await OnboardingEntry.complete();
        expect(Pref.onboardingVersion, previous);
      }
    },
  );

  test('legacy guest settings skip setup and are kept intact', () async {
    await GStorage.setting.put(SettingBoxKey.themeMode, 1);
    await OnboardingEntry.prepare();
    expect(OnboardingEntry.shouldShow, isFalse);
    expect(GStorage.setting.get(SettingBoxKey.themeMode), 1);
    expect(
      GStorage.setting.containsKey(SettingBoxKey.enableSponsorBlock),
      isFalse,
    );
    await GStorage.setting.clear();
    await OnboardingEntry.prepare();
    expect(OnboardingEntry.shouldShow, isFalse);
  });

  test('an existing account alone identifies a legacy install', () async {
    final account = LoginAccount(
      BiliCookieJar.fromJson({'DedeUserID': '123'}),
      null,
      null,
      {},
      'test-device',
    );
    await Accounts.account.put('123', account);
    await OnboardingEntry.prepare();
    expect(OnboardingEntry.shouldShow, isFalse);
    expect(Accounts.account.get('123'), same(account));
  });

  test(
    'local activity also identifies old installations without accounts',
    () async {
      for (final box in [
        GStorage.localCache,
        GStorage.video,
        GStorage.historyWord,
        GStorage.watchProgress,
      ]) {
        await GStorage.localCache.clear();
        await box.put('1', 1);
        await OnboardingEntry.prepare();
        expect(OnboardingEntry.shouldShow, isFalse, reason: box.name);
        await box.clear();
      }
    },
  );
}
