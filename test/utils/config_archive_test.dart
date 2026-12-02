import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:ex_piliplus/common/constants.dart';
import 'package:ex_piliplus/models/common/app_font_family.dart';
import 'package:ex_piliplus/models/common/account_type.dart';
import 'package:ex_piliplus/models/common/comment_plus_one_mode.dart';
import 'package:ex_piliplus/models/user/danmaku_rule.dart';
import 'package:ex_piliplus/services/app_font_manager.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/config_archive.dart';
import 'package:ex_piliplus/utils/path_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:path/path.dart' as path;

Uint8List _archive(
  Map<String, Object?> entries, {
  String appName = Constants.appName,
  int formatVersion = 0x00010000,
}) {
  final archive = Archive()
    ..addFile(
      ArchiveFile.string(
        'meta.json',
        jsonEncode({
          'type': 'data_archive',
          'formatVersion': formatVersion,
          'appName': appName,
        }),
      ),
    );
  for (final entry in entries.entries) {
    archive.addFile(
      entry.value is Uint8List
          ? ArchiveFile.bytes(entry.key, entry.value as Uint8List)
          : ArchiveFile.string(entry.key, jsonEncode(entry.value)),
    );
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Future<ImportResult?> _import(Uint8List bytes) => ConfigArchive.import(
  bytes,
  onWarning: (_) async => true,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temporary;

  setUpAll(() async {
    temporary = await Directory.systemTemp.createTemp(
      'expiliplus-archive-test-',
    );
    appSupportDirPath = temporary.path;
    Hive.init(path.join(temporary.path, 'hive'));
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');
    GStorage.historyWord = await Hive.openBox('historyWord');
    GStorage.reply = null;
    Accounts.account = await Hive.openBox<LoginAccount>('account');
  });

  setUp(() async {
    await Future.wait([
      GStorage.setting.clear(),
      GStorage.video.clear(),
      GStorage.localCache.clear(),
      GStorage.historyWord.clear(),
      Accounts.account.clear(),
    ]);
    final legacyFont = File(
      path.join(temporary.path, ConfigArchive.fontFileName),
    );
    if (legacyFont.existsSync()) await legacyFont.delete();
    final fonts = Directory(path.join(temporary.path, PathUtils.appFontDir));
    if (fonts.existsSync()) await fonts.delete(recursive: true);
  });

  tearDownAll(() async {
    await Hive.close();
    await temporary.delete(recursive: true);
  });

  test('restores replies when the imported settings enable saving', () async {
    expect(GStorage.reply, isNull);
    await GStorage.setting.put(SettingBoxKey.saveReply, false);
    final result = await _import(
      _archive({
        'setting.json': {
          'setting': {SettingBoxKey.saveReply: true},
          'video': {},
        },
        'reply.json': [
          {
            'id': '123',
            'content': {'message': 'saved comment'},
          },
        ],
      }),
    );
    expect(Pref.saveReply, isTrue);
    expect(result!.appliedFiles, contains('reply.json'));
    expect(result.message, isNull);
    expect(GStorage.reply!.containsKey('123'), isTrue);
    await GStorage.reply!.close();
    GStorage.reply = null;
  });

  test('restores reply data without enabling comment saving', () async {
    await GStorage.setting.put(SettingBoxKey.saveReply, false);
    final result = await _import(
      _archive({
        'reply.json': [
          {
            'id': '456',
            'content': {'message': 'archived comment'},
          },
        ],
      }),
    );
    expect(Pref.saveReply, isFalse);
    expect(GStorage.reply, isNull);
    expect(result!.appliedFiles, contains('reply.json'));
    expect(result.message, isNull);
    final box = await GStorage.openReplyBox();
    expect(box.containsKey('456'), isTrue);
    await box.close();
  });

  test(
    'ZIP round-trips ExP settings, SyncPlay, filters and uploader lists',
    () async {
      await GStorage.setting.putAll({
        SettingBoxKey.showRandomVideoButton: true,
        SettingBoxKey.commentPlusOneMode:
            CommentPlusOneMode.selectedUploaders.index,
        SettingBoxKey.customThemeColor: 0xFF123456,
        SettingBoxKey.appLanguage: 'en',
        'syncPlayRoomHistory': ['room-a'],
      });
      await GStorage.video.put('enableHA', false);
      await GStorage.localCache.putAll({
        LocalCacheKey.commentPlusOneUpMids: {42},
        LocalCacheKey.dynamicBannedMids: {100},
        LocalCacheKey.danmakuFilterRules: RuleFilter(
          ['spoiler'],
          [RegExp('a+b', caseSensitive: false)],
          {'uid'},
        ),
      });
      final out = OutputMemoryStream();
      ConfigArchive.export(out);
      final bytes = Uint8List.fromList(out.getBytes());
      out.closeSync();
      await GStorage.setting.clear();
      await GStorage.video.clear();
      await GStorage.localCache.clear();
      await GStorage.localCache.put(LocalCacheKey.onboardingVersion, 99);

      final result = await _import(bytes);
      expect(result!.settingsApplied, isTrue);
      expect(result.accountsApplied, isFalse);
      expect(result.message, isNull);
      expect(Pref.showRandomVideoButton, isTrue);
      expect(GStorage.setting.get('syncPlayRoomHistory'), ['room-a']);
      expect(GStorage.setting.get(SettingBoxKey.customThemeColor), 0xFF123456);
      expect(GStorage.video.get('enableHA'), isFalse);
      expect(Pref.commentPlusOneUpMids, {42});
      expect(Pref.dynamicBannedMids, {100});
      expect(Pref.danmakuFilterRule.dmFilterString, ['spoiler']);
      expect(Pref.danmakuFilterRule.dmRegExp.single.pattern, 'a+b');
      expect(Pref.danmakuFilterRule.dmUid, {'uid'});
      expect(GStorage.localCache.get(LocalCacheKey.onboardingVersion), 99);
    },
  );

  test(
    'legacy PiliPlus archives with no optional ExP entries still import',
    () async {
      final result = await _import(
        _archive({
          'setting.json': {
            'setting': {'volume': 75},
            'video': {},
          },
          'account.json': {},
        }, appName: 'PiliPlus'),
      );
      expect(result!.settingsApplied, isTrue);
      expect(result.accountsApplied, isFalse);
      expect(GStorage.setting.get('volume'), 75);
    },
  );

  test(
    'metadata-only archive reports no restored settings or accounts',
    () async {
      final result = await _import(_archive({}));
      expect(result!.hasAppliedData, isFalse);
      expect(result.settingsApplied, isFalse);
      expect(result.accountsApplied, isFalse);
    },
  );

  test('canceling compatibility warning applies nothing', () async {
    final result = await ConfigArchive.import(
      _archive({
        'setting.json': {'setting': {}, 'video': {}},
      }, appName: 'Other app'),
      onWarning: (_) async => false,
    );
    expect(result, isNull);
    expect(GStorage.setting.isEmpty, isTrue);
  });

  test(
    'invalid later JSON section cannot overwrite current settings',
    () async {
      await GStorage.setting.put('sentinel', 'kept');
      await expectLater(
        _import(
          _archive({
            'setting.json': {'setting': {}, 'video': {}},
            'search.json': [123],
          }),
        ),
        throwsFormatException,
      );
      expect(GStorage.setting.get('sentinel'), 'kept');
    },
  );

  test('null known sections are rejected before applying settings', () async {
    await GStorage.setting.put('sentinel', 'kept');
    for (final name in [
      'account.json',
      'blacklist.json',
      'reply.json',
      'search.json',
    ]) {
      await expectLater(
        _import(
          _archive({
            'setting.json': {'setting': {}, 'video': {}},
            name: null,
          }),
        ),
        throwsFormatException,
      );
      expect(GStorage.setting.get('sentinel'), 'kept');
    }
  });

  test(
    'invalid accounts fail before writing and do not expose payload',
    () async {
      await GStorage.setting.put('sentinel', 'kept');
      try {
        await _import(
          _archive({
            'setting.json': {'setting': {}, 'video': {}},
            'account.json': {
              '123': {'cookies': 'private-cookie-value'},
            },
          }),
        );
        fail('Expected invalid account data to fail');
      } on FormatException catch (error) {
        expect(error.toString(), isNot(contains('private-cookie-value')));
      }
      expect(GStorage.setting.get('sentinel'), 'kept');
      expect(Accounts.account.isEmpty, isTrue);
    },
  );

  test(
    'account export retains every account credential and role assignment',
    () async {
      for (final mid in ['101', '102']) {
        final account = LoginAccount(
          BiliCookieJar.fromJson({'DedeUserID': mid, 'bili_jct': 'csrf-$mid'}),
          'access-$mid',
          'refresh-$mid',
          {mid == '101' ? AccountType.main : AccountType.video},
          'device-$mid',
        );
        await Accounts.account.put(mid, account);
      }
      final out = OutputMemoryStream();
      ConfigArchive.export(out);
      final archive = ZipDecoder().decodeBytes(out.getBytes());
      final accounts =
          jsonDecode(utf8.decode(archive.find('account.json')!.content)) as Map;
      expect(accounts.keys, unorderedEquals(['101', '102']));
      final restored = LoginAccount.fromJson(accounts['102']);
      expect(restored.mid, 102);
      expect(restored.accessKey, 'access-102');
      expect(restored.refresh, 'refresh-102');
      expect(restored.buvid, 'device-102');
      expect(restored.csrf, 'csrf-102');
      expect(restored.type, {AccountType.video});
      out.closeSync();
    },
  );

  test(
    'invalid font bytes cannot partially restore archive settings',
    () async {
      await GStorage.setting.put('sentinel', 'kept');
      await expectLater(
        _import(
          _archive({
            'setting.json': {
              'setting': {
                SettingBoxKey.appFontFamily:
                    AppFontFamily.sourceHanSerifCn.name,
              },
              'video': {},
            },
            'fonts/${AppFontFamily.sourceHanSerifCn.fileName}':
                Uint8List.fromList([1, 2]),
          }),
        ),
        throwsFormatException,
      );
      expect(GStorage.setting.get('sentinel'), 'kept');
    },
  );

  test(
    'selected managed font is restored with its preference on a fresh device',
    () async {
      final fixture = File('build/test-fonts/SourceHanSerifCN-Regular.otf');
      expect(
        fixture.existsSync(),
        isTrue,
        reason: 'Use the CI CJK font fixture',
      );
      const font = AppFontFamily.sourceHanSerifCn;
      final target = File(
        path.join(temporary.path, PathUtils.appFontDir, font.fileName!),
      );
      await target.parent.create(recursive: true);
      await fixture.copy(target.path);
      await GStorage.setting.put(SettingBoxKey.appFontFamily, font.name);
      final out = OutputMemoryStream();
      ConfigArchive.export(out);
      final bytes = Uint8List.fromList(out.getBytes());
      out.closeSync();
      await target.delete();
      await GStorage.setting.clear();
      final result = await _import(bytes);
      expect(result!.settingsApplied, isTrue);
      expect(result.fontsApplied, isTrue);
      expect(result.message, isNull);
      expect(Pref.appFontFamily, font);
      expect(AppFontManager.isDownloaded(font), isTrue);
      expect(await target.readAsBytes(), await fixture.readAsBytes());
    },
  );

  test(
    'legacy custom font works until an explicit modern selection overrides it',
    () async {
      final fixture = File('build/test-fonts/SourceHanSerifCN-Regular.otf');
      final result = await _import(
        _archive({
          'setting.json': {
            'setting': {SettingBoxKey.appFont: 'archive/legacy-font'},
            'video': {},
          },
          ConfigArchive.fontFileName: await fixture.readAsBytes(),
        }),
      );
      expect(result!.settingsApplied, isTrue);
      expect(result.fontsApplied, isTrue);
      expect(result.message, isNull);
      expect(
        AppFontManager.fontFamilyFor(Pref.appFontFamily),
        'archive/legacy-font',
      );
      await GStorage.setting.put(
        SettingBoxKey.appFontFamily,
        AppFontFamily.system.name,
      );
      expect(AppFontManager.fontFamilyFor(Pref.appFontFamily), isNull);
      await GStorage.setting.delete(SettingBoxKey.appFontFamily);
      await GStorage.setting.delete(SettingBoxKey.appFont);
      expect(AppFontManager.fontFamilyFor(Pref.appFontFamily), isNull);
    },
  );

  test('unsafe paths and oversized decompressed entries are rejected before writes', () async {
    await GStorage.setting.put('sentinel', 'kept');
    await expectLater(
      _import(_archive({'../setting.json': {}})),
      throwsFormatException,
    );
    final archive = Archive()
      ..addFile(
        ArchiveFile.string(
          'meta.json',
          jsonEncode({'type': 'data_archive', 'formatVersion': 0x10000}),
        ),
      )
      ..addFile(
        ArchiveFile.bytes('unknown.bin', Uint8List(64 * 1024 * 1024 + 1)),
      );
    await expectLater(
      _import(Uint8List.fromList(ZipEncoder().encode(archive))),
      throwsFormatException,
    );
    expect(GStorage.setting.get('sentinel'), 'kept');
  });

  test('duplicate known member names are rejected before writes', () async {
    final out = OutputMemoryStream();
    ZipEncoder()
      ..startEncode(out)
      ..add(
        ArchiveFile.string(
          'meta.json',
          jsonEncode({'type': 'data_archive', 'formatVersion': 0x10000}),
        ),
      )
      ..add(ArchiveFile.string('search.json', '[]'))
      ..add(ArchiveFile.string('search.json', '["duplicate"]'))
      ..endEncode();
    await expectLater(
      _import(Uint8List.fromList(out.getBytes())),
      throwsFormatException,
    );
    out.closeSync();
  });
}
