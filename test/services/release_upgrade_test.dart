import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as path;
import 'package:yuri/models/common/account_type.dart';
import 'package:yuri/models/user/info.dart';
import 'package:yuri/pages/onboarding/entry.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/services/release_upgrade.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/accounts/account.dart';
import 'package:yuri/utils/path_utils.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/storage_pref.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;
  late Directory root;
  late Directory hive;
  late Directory journal;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('yuri-upgrade-');
    root = await Directory(path.join(temp.path, 'support')).create();
    hive = await Directory(path.join(root.path, 'hive')).create();
    journal = Directory(path.join(root.path, '.yuri-upgrade-2'));
  });
  tearDown(() async {
    await GStorage.close();
    await Hive.close();
    await temp.delete(recursive: true);
  });

  test(
    'real 1.0.3 box layout preserves user data and shows welcome once',
    () async {
      appSupportDirPath = root.path;
      Hive.init(hive.path);
      GStorage.regAdapter();
      final roles = AccountType.values.toSet();
      final accounts = await Hive.openBox<LoginAccount>('account');
      await accounts.put(
        '123',
        LoginAccount(
          BiliCookieJar.fromJson({'DedeUserID': '123'}),
          null,
          null,
          roles,
          'fixture',
        ),
      );
      final user = await Hive.openBox<UserInfoData>('userInfo');
      await user.put('userInfoCache', UserInfoData(mid: 123, uname: 'Fixture'));
      final cache = await Hive.openBox<dynamic>('localCache');
      await cache.put(LocalCacheKey.onboardingVersion, 1);
      await cache.put(LocalCacheKey.dynamicBannedMids, <int>{42});
      final setting = await Hive.openBox<dynamic>('setting');
      final missing = path.join(temp.path, 'unmounted');
      await setting.putAll({
        SettingBoxKey.downloadPath: missing,
        SettingBoxKey.enableSponsorBlock: true,
        SettingBoxKey.autoUpdate: false,
        SettingBoxKey.navBarSort: [1, 0],
        SettingBoxKey.recommendCardWidth: 270.0,
        'unknownOverride': 'retain',
      });
      final video = await Hive.openBox<dynamic>('video');
      await video.put('fixturePlayerChoice', 1.75);
      final progress = await Hive.openBox<int>('watchProgress');
      await progress.put('91', 124);
      final drafts = await Hive.openBox<Uint8List>('reply');
      await drafts.put('12', Uint8List.fromList([1, 2, 3]));
      final history = await Hive.openBox<dynamic>('historyWord');
      await history.put('cacheList', ['one', 'two']);
      await Hive.close();
      final media = await File(
        path.join(root.path, 'download', '3', 'entry.json'),
      ).create(recursive: true);
      await media.writeAsString('untouched');
      final script = await File(path.join(root.path, 'lua', 'v1.json'))
          .create(recursive: true);
      await script.writeAsString('untouched');
      await GStorage.init();
      await OnboardingEntry.prepare();
      expect(OnboardingEntry.shouldShow, isFalse);
      expect(ReleaseUpgrade.welcomePending, isTrue);
      expect(Accounts.account.get('123')!.type, roles);
      expect(GStorage.userInfo.get('userInfoCache')!.mid, 123);
      expect(GStorage.localCache.get(LocalCacheKey.dynamicBannedMids), {42});
      expect(GStorage.historyWord.get('cacheList'), ['one', 'two']);
      expect(GStorage.watchProgress.get('91'), 124);
      expect(GStorage.reply!.get('12'), [1, 2, 3]);
      expect(GStorage.video.get('fixturePlayerChoice'), 1.75);
      expect(Pref.enableSponsorBlock, isTrue);
      expect(Pref.enableBiliSmartSkip, isFalse);
      expect(GStorage.setting.get(SettingBoxKey.autoUpdate), isFalse);
      expect(GStorage.setting.get(SettingBoxKey.navBarSort), [1, 0]);
      expect(GStorage.setting.get(SettingBoxKey.recommendCardWidth), 270.0);
      expect(GStorage.setting.get('unknownOverride'), 'retain');
      expect(
        await PathUtils.availableDownloadRoot(Pref.downloadPath, 'default'),
        'default',
      );
      expect(Pref.downloadPath, missing);
      expect(Directory(missing).existsSync(), isFalse);
      await Directory(missing).create();
      expect(
        await PathUtils.availableDownloadRoot(Pref.downloadPath, 'default'),
        missing,
      );
      expect(await media.readAsString(), 'untouched');
      expect(await script.readAsString(), 'untouched');
      expect(
        Directory(path.join(journal.path, 'pending')).existsSync(),
        isFalse,
      );
      await GStorage.close();
      await GStorage.init();
      expect(ReleaseUpgrade.welcomePending, isTrue);
      await ReleaseUpgrade.acknowledgeWelcome();
      await GStorage.close();
      await GStorage.init();
      expect(ReleaseUpgrade.welcomePending, isFalse);
      expect(Pref.enableSponsorBlock, isTrue);
      await GStorage.close();

      // Simulate an already configured 1.1 Dev store in the same fixture.
      await journal.delete(recursive: true);
      final dev = await Hive.openBox<dynamic>('setting');
      final layout = {
        'home': [1, 2],
        'active': 'test-profile',
      };
      await dev.put(StudioLayout.mobileStorageKey, layout);
      await dev.put(SettingBoxKey.enableSponsorBlock, false);
      await dev.put(SettingBoxKey.enableBiliSmartSkip, true);
      await Hive.close();
      await GStorage.init();
      expect(GStorage.setting.get(StudioLayout.mobileStorageKey), layout);
      expect(Pref.enableSponsorBlock, isFalse);
      expect(Pref.enableBiliSmartSkip, isTrue);
      expect(ReleaseUpgrade.welcomePending, isTrue);
    },
  );

  test('first install stays silent even on reopening', () async {
    final seen = <bool>[];
    for (var i = 0; i < 2; i++) {
      await ReleaseUpgrade.run(
        root.path,
        open: (strict) async {
          seen.add(strict);
          await File(path.join(hive.path, 'setting.hive'))
              .writeAsString('first launch');
          return i != 0;
        },
        close: () async {},
      );
      expect(ReleaseUpgrade.welcomePending, isFalse);
    }
    expect(seen, [false, false]);
  });

  test(
    'failed open or migration restores raw boxes and compacted file',
    () async {
      final account = File(path.join(hive.path, 'account.hive'));
      final compact = File(path.join(hive.path, 'setting.hivec'));
      final promoted = File(path.join(hive.path, 'setting.hive'));
      await account.writeAsString('original');
      await compact.writeAsString('compacting');
      var closed = false;
      await expectLater(
        ReleaseUpgrade.run(
          root.path,
          open: (strict) async {
            expect(strict, isTrue);
            await compact.rename(promoted.path);
            await account.writeAsString('partial');
            throw const FileSystemException('simulated write failure');
          },
          close: () async {
            closed = true;
          },
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(closed, isTrue);
      expect(await account.readAsString(), 'original');
      expect(await compact.readAsString(), 'compacting');
      expect(promoted.existsSync(), isFalse);
      expect(File(path.join(journal.path, 'committed')).existsSync(), isFalse);
    },
  );

  test(
    'restart midway through rollback verifies already restored boxes',
    () async {
      final pending = await Directory(path.join(journal.path, 'pending'))
          .create(recursive: true);
      final account = File(path.join(hive.path, 'account.hive'));
      final setting = File(path.join(hive.path, 'setting.hive'));
      await account.writeAsString('a');
      await setting.writeAsString('partial');
      await File(path.join(pending.path, 'setting.hive')).writeAsString('b');
      await File(path.join(pending.path, 'manifest.json')).writeAsString(
        jsonEncode({
          'account.hive': sha256.convert([97]).toString(),
          'setting.hive': sha256.convert([98]).toString(),
        }),
      );
      await ReleaseUpgrade.run(
        root.path,
        open: (strict) async {
          expect(strict, isTrue);
          expect(await account.readAsString(), 'a');
          expect(await setting.readAsString(), 'b');
          return true;
        },
        close: () async {},
      );
      expect(pending.existsSync(), isFalse);
      expect(ReleaseUpgrade.welcomePending, isTrue);
    },
  );

  test('damaged snapshot stops before opening or altering live data', () async {
    final pending = await Directory(path.join(journal.path, 'pending'))
        .create(recursive: true);
    final live = File(path.join(hive.path, 'setting.hive'));
    await live.writeAsString('still valid');
    await File(path.join(pending.path, 'setting.hive'))
        .writeAsString('corrupt');
    await File(path.join(pending.path, 'manifest.json'))
        .writeAsString(jsonEncode({'setting.hive': 'wrong'}));
    await expectLater(
      ReleaseUpgrade.run(
        root.path,
        open: (_) async => fail('opened'),
        close: () async {},
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(await live.readAsString(), 'still valid');
    expect(pending.existsSync(), isTrue);
  });
  test(
    'an unexpectedly modified database prevents commit and is restored',
    () async {
      final file = File(path.join(hive.path, 'watchprogress.hive'));
      await file.writeAsString('progress');
      await expectLater(
        ReleaseUpgrade.run(
          root.path,
          open: (strict) async {
            await file.writeAsString('unexpected change');
            return true;
          },
          close: () async {},
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(await file.readAsString(), 'progress');
      expect(File(path.join(journal.path, 'committed')).existsSync(), isFalse);
    },
  );
  for (final mode in [
    'tail',
    'short header',
    'crc',
    'middle length',
    'last length',
    'first frame',
  ]) {
    test('strict Hive upgrade: $mode', () async {
      Hive.init(hive.path);
      final box = await Hive.openBox<int>('watchprogress');
      await box.put('one', 11);
      await box.put('two', 22);
      await box.put('three', 33);
      await Hive.close();
      final live = File(path.join(hive.path, 'watchprogress.hive'));
      final original = await live.readAsBytes();
      final data = ByteData.sublistView(original);
      final second = data.getUint32(0, Endian.little);
      final third = second + data.getUint32(second, Endian.little);
      final broken = switch (mode) {
        'tail' => original.sublist(0, original.length - 2),
        'short header' => original.sublist(0, third + 2),
        'first frame' => original.sublist(0, second - 1),
        'last length' => Uint8List.fromList(original)..[third] = 180,
        'middle length' => Uint8List.fromList(original)..[second] = 180,
        _ => Uint8List.fromList(original)..[third - 1] ^= 1,
      };
      await live.writeAsBytes(broken);
      Future<void> start() => ReleaseUpgrade.run(
        root.path,
        open: (strict) async {
          final opened = await Hive.openBox<int>(
            'watchprogress',
            crashRecovery: !strict,
          );
          expect(opened.toMap(), {'one': 11, 'two': 22});
          return true;
        },
        close: Hive.close,
      );
      if (mode == 'tail' || mode == 'short header') {
        await start();
        await Hive.close();
        expect(await live.readAsBytes(), original.sublist(0, third));
        final protected = File(
          path.join(
            journal.path,
            'originals',
            'watchprogress.hive.${sha256.convert(broken)}',
          ),
        );
        expect(await protected.readAsBytes(), broken);
        await live.writeAsBytes(broken);
        await start();
        await Hive.close();
        expect(await live.readAsBytes(), original.sublist(0, third));
      } else {
        await expectLater(start(), throwsA(isA<HiveError>()));
        expect(await live.readAsBytes(), broken);
        expect(
          File(path.join(journal.path, 'committed')).existsSync(),
          isFalse,
        );
      }
    });
  }
}
