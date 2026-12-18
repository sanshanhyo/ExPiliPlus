import 'dart:convert';
import 'dart:typed_data';

import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/models/dynamics/result.dart';
import 'package:ex_piliplus/utils/recommend_filter.dart';
import 'package:ex_piliplus/utils/settings_backup.dart';
import 'package:ex_piliplus/utils/settings_import.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

/// Trigger a write failure *after* Hive has accepted part of a restore.
class _FailOnce implements Box<dynamic> {
  _FailOnce(this.box);
  final Box<dynamic> box;
  bool fail = true;
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      box.get(key, defaultValue: defaultValue);
  @override
  bool containsKey(dynamic key) => box.containsKey(key);
  @override
  Future<void> putAll(Map<dynamic, dynamic> entries) async {
    await box.putAll(entries);
    if (fail) {
      fail = false;
      throw StateError('injected write failure');
    }
  }

  @override
  Future<void> deleteAll(Iterable<dynamic> keys) => box.deleteAll(keys);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.video = await Hive.openBox('video', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);
  setUp(() async {
    await GStorage.setting.clear();
    await GStorage.video.clear();
    await GStorage.localCache.clear();
    await GStorage.setting.put(SettingBoxKey.replyMinLevel, 3);
    await GStorage.video.put(VideoBoxKey.playSpeedDefault, 1.75);
    await GStorage.localCache.put('unrelated', 42);
  });

  test(
    'rejects foreign JSON, invalid sections, version and filters before writes',
    () async {
      final revision = GStorage.importRevision.value;
      final old = GStorage.setting.toMap();
      final previousVideo = GStorage.video.toMap();
      for (final invalid in [
        [],
        {},
        {
          '101': {
            'type': [0],
          },
        },
        {'setting': {}, 'video': {}},
        {
          'setting': {'unknown': true},
        },
        {
          'video': {'unknown': true},
        },
        {
          'setting': {SettingBoxKey.autoPlayEnable: 'true'},
        },
        {
          'setting': {SettingBoxKey.minUpFollowerCountForRecommend: '1'},
        },
        {
          'setting': {SettingBoxKey.replySortType: -1},
        },
        {
          'setting': {
            SettingBoxKey.navBarSort: [0, 0],
          },
        },
        {
          'setting': {
            SettingBoxKey.tabBarSort: [999],
          },
        },
        {
          'setting': {SettingBoxKey.danmakuOpacity: 2},
        },
        {
          'setting': {
            SettingBoxKey.windowSize: [23],
          },
        },
        {
          'setting': {
            SettingBoxKey.windowPosition: [1, '2'],
          },
        },
        {
          'setting': {
            SettingBoxKey.preferCodecs: ['invalid'],
          },
        },
        {
          'setting': {SettingBoxKey.CDNService: 'invalid'},
        },
        {
          'setting': {SettingBoxKey.minPlayForRcmd: 3},
          'video': {'unknown': true},
        },
        {
          'video': {VideoBoxKey.playSpeedDefault: '1.5'},
        },
        {
          'video': {VideoBoxKey.playSpeedDefault: 0},
        },
        {
          'video': {VideoBoxKey.longPressSpeedDefault: -1},
        },
        {
          'video': {VideoBoxKey.speedsList: []},
        },
        {
          'video': {
            VideoBoxKey.speedsList: [0.5, 1, '2'],
          },
        },
        {
          'video': {
            VideoBoxKey.speedsList: [1, 0],
          },
        },
        {
          'video': {VideoBoxKey.cacheVideoFit: -1},
        },
        {
          'video': {VideoBoxKey.playRepeat: 999},
        },
        {
          'setting': {SettingBoxKey.themeMode: 1},
          'video': {VideoBoxKey.playSpeedDefault: '1.5'},
        },
        {
          'setting': {SettingBoxKey.themeMode: 1},
          SettingsBackup.exPiliPlusSection: {
            LocalCacheKey.dynamicBannedMids: 'wrong',
          },
        },

        {
          'setting': {'test': true},
          'video': null,
        },
        {
          'setting': {'test': true},
          'video': [],
        },
        {
          'setting': {'test': true},
          SettingsImportPlan.versionKey: 2,
        },
        {
          'setting': {'test': true},
          SettingsBackup.exPiliPlusSection: [],
        },
        {
          'setting': {SettingBoxKey.replyMinLevel: 99},
        },
        {
          'setting': {SettingBoxKey.banWordForReply: '['},
        },
        {
          'setting': {SettingBoxKey.uiScale: 0},
        },
        {
          'setting': {SettingBoxKey.themeMode: 10},
        },
      ]) {
        await expectLater(
          GStorage.importAllSettings(jsonEncode(invalid)),
          throwsFormatException,
        );
        expect(GStorage.setting.toMap(), old);
        expect(GStorage.video.toMap(), previousVideo);
        expect(GStorage.importRevision.value, revision);
      }
    },
  );

  test(
    'single-section legacy settings leave missing boxes and lists intact',
    () async {
      await GStorage.localCache.put(LocalCacheKey.dynamicBannedMids, {101});
      await GStorage.importAllJsonSettings({
        'setting': {SettingBoxKey.replyMinLevel: 6},
        SettingsBackup.exPiliPlusSection: {
          SettingBoxKey.replyUidLengthLimit: 8,
        },
      });
      expect(GStorage.video.get(VideoBoxKey.playSpeedDefault), 1.75);
      expect(GStorage.localCache.get(LocalCacheKey.dynamicBannedMids), {101});
      expect(GStorage.setting.get(SettingBoxKey.replyMinLevel), 6);
      final before = GStorage.setting.toMap();
      await GStorage.importAllJsonSettings({
        'video': {VideoBoxKey.playSpeedDefault: 1.25},
      });
      expect(GStorage.setting.toMap(), before);
      expect(GStorage.video.get(VideoBoxKey.playSpeedDefault), 1.25);
    },
  );

  test(
    'restored integer speeds and JSON numeric lists match typed readers',
    () async {
      await GStorage.importAllJsonSettings({
        'setting': {
          SettingBoxKey.uiScale: 1,
          SettingBoxKey.danmakuOpacity: 1,
          SettingBoxKey.recommendCardWidth: 200,
          SettingBoxKey.dynamicDetailRatio: [60, 40],
          SettingBoxKey.appFontWeight: true,
          'futureOption': {'enabled': true},
        },
        'video': {
          VideoBoxKey.playSpeedDefault: 1,
          VideoBoxKey.longPressSpeedDefault: 3,
          VideoBoxKey.speedsList: [0.5, 1, 1.5, 2],
          VideoBoxKey.playRepeat: 0,
          VideoBoxKey.cacheVideoFit: 1,
          'futurePlaybackOption': true,
        },
      });
      expect(Pref.uiScale, 1.0);
      expect(Pref.danmakuOpacity, 1.0);
      expect(Pref.recommendCardWidth, 200.0);
      expect(Pref.dynamicDetailRatio, [60.0, 40.0]);
      expect(Pref.appFontWeight, -1);
      expect(Pref.playSpeedDefault, 1.0);
      expect(Pref.longPressSpeedDefault, 3.0);
      expect(Pref.speedList, [0.5, 1.0, 1.5, 2.0]);
      expect(Pref.playRepeat.index, 0);
      expect(Pref.cacheVideoFit, 1);
      expect(GStorage.setting.get('futureOption'), {'enabled': true});
      expect(GStorage.video.get('futurePlaybackOption'), isTrue);
      await GStorage.importAllSettings(GStorage.exportAllSettings());
      expect(Pref.playSpeedDefault, 1.0);
    },
  );

  test('failed cache write rolls back both boxes and affected keys', () async {
    final importer = SettingsImporter(
      GStorage.setting,
      GStorage.video,
      _FailOnce(GStorage.localCache),
    );
    await GStorage.localCache.put(LocalCacheKey.dynamicBannedMids, {101});
    final original = GStorage.setting.toMap();
    final previousVideo = GStorage.video.toMap();
    final previousCache = GStorage.localCache.toMap();
    final plan = GStorage.prepareSettingsImport({
      'setting': {SettingBoxKey.antiGoodsReply: true},
      'video': {VideoBoxKey.playRepeat: 2},
      SettingsBackup.exPiliPlusSection: {
        LocalCacheKey.dynamicBannedMids: [202],
        LocalCacheKey.commentPlusOneUpMids: [101],
      },
    });
    await expectLater(importer.apply(plan), throwsStateError);
    expect(GStorage.setting.toMap(), original);
    expect(GStorage.video.toMap(), previousVideo);
    expect(GStorage.localCache.toMap(), previousCache);
    await importer.apply(plan);
    expect(GStorage.localCache.get(LocalCacheKey.dynamicBannedMids), {202});
    expect(GStorage.localCache.get('unrelated'), 42);
  });

  test(
    'commit publishes once and refreshes pre-existing filter caches before use',
    () async {
      ReplyGrpc.replyMinLevel = 1;
      ReplyGrpc.replyUsernameFilterList = 'old';
      ReplyGrpc.enableFilter = false;
      ReplyGrpc.blockReplyAtCount = 8;
      RecommendFilter.minDurationForRcmd = 42;
      DynamicsDataModel.enableFilter = false;
      final events = <Object?>[];
      void onChange() {
        events.add([
          ReplyGrpc.replyMinLevel,
          GStorage.video.get(VideoBoxKey.playSpeedDefault),
        ]);
      }

      GStorage.importRevision.addListener(onChange);
      addTearDown(() => GStorage.importRevision.removeListener(onChange));
      await GStorage.importAllJsonSettings({
        'setting': {
          SettingBoxKey.replyMinLevel: 4,
          SettingBoxKey.banWordForReply: 'new',
          SettingBoxKey.replyUsernameFilterList: 'author',
          SettingBoxKey.banWordForDyn: 'topic',
        },
        'video': {VideoBoxKey.playSpeedDefault: 1.25},
      });
      expect(events, [
        [4, 1.25],
      ]);
      expect(ReplyGrpc.replyUsernameFilterList, 'author');
      expect(ReplyGrpc.blockReplyAtCount, isNull);
      expect(ReplyGrpc.enableFilter, isTrue);
      expect(ReplyGrpc.replyRegExp.hasMatch('NEW'), isTrue);
      expect(RecommendFilter.minDurationForRcmd, 0);
      expect(DynamicsDataModel.enableFilter, isTrue);
      final exported = jsonDecode(GStorage.exportAllSettings());
      expect(exported[SettingsImportPlan.versionKey], 1);
    },
  );
}
