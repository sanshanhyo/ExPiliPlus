import 'dart:async';

import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/dynamic/dynamics_type.dart';
import 'package:ex_piliplus/models/dynamics/result.dart';
import 'package:ex_piliplus/models/user/info.dart';
import 'package:ex_piliplus/pages/dynamics/controller.dart';
import 'package:ex_piliplus/pages/dynamics/desktop_controller.dart';
import 'package:ex_piliplus/services/account_service.dart';
import 'package:ex_piliplus/utils/settings_backup.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

class _MemoryBox implements Box<dynamic> {
  final entries = <dynamic, dynamic>{};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      entries[key] ?? defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async => entries[key] = value;

  @override
  Future<void> putAll(Map<dynamic, dynamic> updates) async =>
      entries.addAll(updates);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EmptyUserBox implements Box<UserInfoData> {
  @override
  UserInfoData? get(dynamic key, {UserInfoData? defaultValue}) => defaultValue;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _post(String id, Object mid) => {
  'id_str': id,
  'type': 'DYNAMIC_TYPE_WORD',
  'modules': {
    'module_author': {'mid': mid, 'name': 'Author $mid'},
  },
};

DynamicsDataModel _page(List<Map<String, dynamic>> posts, {String? next}) =>
    DynamicsDataModel.fromJson({
      'items': posts,
      'offset': next,
      'has_more': next != null,
    });

List<String> _ids(DesktopDynamicsController controller) => controller
    .loadingState
    .value
    .dataOrNull!
    .map((item) => item.idStr as String)
    .toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final setting = _MemoryBox();
  final cache = _MemoryBox();
  late DynamicsController dynamics;

  DesktopDynamicsController makeFeed(DesktopDynamicsLoader loader) {
    final controller = DesktopDynamicsController(
      loader: loader,
      bannedMids: () => dynamics.bannedMids,
      clearUnread: () {},
      accountMid: () => 1,
    );
    dynamics.desktopFeedController = controller;
    addTearDown(controller.onClose);
    return controller;
  }

  setUpAll(() {
    GStorage.setting = setting;
    GStorage.localCache = cache;
    GStorage.userInfo = _EmptyUserBox();
  });
  setUp(() {
    setting.entries.clear();
    cache.entries.clear();
    Get.testMode = true;
    Get.put(AccountService());
    dynamics = DynamicsController();
    addTearDown(dynamics.scrollController.dispose);
  });
  tearDown(Get.reset);

  test(
    'parser hides blocked authors in the mixed feed and keeps the author feed',
    () {
      final response = <String, dynamic>{
        'items': [_post('3', '42'), _post('2', 42), _post('1', 7)],
        'has_more': false,
      };
      expect(
        DynamicsDataModel.fromJson(
          response,
          bannedMids: {42},
        ).items!.map((item) => item.idStr),
        ['1'],
      );
      expect(
        DynamicsDataModel.fromJson(
          response,
          type: DynamicsTabType.up,
          bannedMids: {42},
        ).items!.map((item) => item.idStr),
        ['3', '2', '1'],
      );
    },
  );

  test(
    'temporary block removes loaded and stale paginated posts immediately',
    () async {
      final pending = Completer<LoadingState<DynamicsDataModel>>();
      final feed = makeFeed((mid, offset, blocked) async {
        if (offset != null) return pending.future;
        return Success(_page([_post('11', 42), _post('10', 7)], next: 'more'));
      });
      await feed.queryData();
      final more = feed.onLoadMore();

      // A block can come from dynamic details, which have no card callback.
      dynamics.blockAuthorTemporarily(42);
      expect(_ids(feed), ['10']);
      pending.complete(Success(_page([_post('9', 42), _post('8', 7)])));
      await more;
      expect(_ids(feed), ['10', '8']);

      await feed.onRefresh();
      expect(_ids(feed), ['10']);
      expect(Pref.dynamicBannedMids, isEmpty);
    },
  );

  test(
    'stored rules honor the switch and take effect for a fresh controller',
    () async {
      await Pref.setDynamicAuthorPermanentlyBlocked(42, true, name: 'Author');
      Future<LoadingState<DynamicsDataModel>> load(
        int mid,
        String? offset,
        Set<int> blocked,
      ) async =>
          Success(_page([_post('11', 42), _post('10', 7), _post('9', 8)]));
      final feed = makeFeed(load);
      await feed.queryData();
      expect(_ids(feed), ['11', '10', '9']);

      setting.entries[SettingBoxKey.enablePermanentDynamicBlock] = true;
      final reopened = makeFeed(load);
      await reopened.queryData();
      expect(_ids(reopened), ['10', '9']);

      await dynamics.setAuthorPermanentlyBlocked(7, true, name: 'Also blocked');
      expect(_ids(reopened), ['9']);
      await dynamics.setAuthorPermanentlyBlocked(7, false);
      await reopened.onRefresh();
      expect(_ids(reopened), ['10', '9']);
      expect(Pref.dynamicBannedMids, {42});
    },
  );

  test(
    'checking for new posts applies rules changed during the request',
    () async {
      final pending = Completer<LoadingState<DynamicsDataModel>>();
      var calls = 0;
      final feed = makeFeed((mid, offset, blocked) async {
        if (++calls == 2) return pending.future;
        return Success(_page([_post('10', 7)]));
      });
      await feed.queryData();
      final check = feed.checkForNewUpdates(force: true);
      dynamics.blockAuthorTemporarily(42);
      pending.complete(Success(_page([_post('11', 42), _post('10', 7)])));
      await check;
      expect(feed.desktopNewUpdates.value, isNull);
      expect(_ids(feed), ['10']);
    },
  );

  test(
    'author feed stays readable while the same author is blocked in All',
    () async {
      final requestRules = <Set<int>>[];
      final feed = makeFeed((mid, offset, blocked) async {
        requestRules.add(blocked);
        return Success(_page([_post('10', 42)]));
      });
      await feed.queryData();
      await feed.selectAuthor(42);
      dynamics.blockAuthorTemporarily(42);
      feed.onBlock(0);
      expect(_ids(feed), ['10']);
      await feed.onRefresh();
      expect(_ids(feed), ['10']);
      expect(requestRules.last, isEmpty);
      await feed.selectAuthor(-1);
      expect(_ids(feed), isEmpty);
      expect(requestRules.last, {42});
    },
  );

  test('older author-only records work and a cleared ID list stays cleared', () async {
    final records = [
      {'mid': 42, 'name': 'Author'},
    ];
    final oldData = {LocalCacheKey.dynamicBannedUpList: records};
    cache.entries.addAll(oldData);
    expect(Pref.dynamicBannedMids, {42});

    final imported = SettingsBackup.prepareExPiliPlusLocalCacheForImport(
      oldData,
    );
    expect(imported[LocalCacheKey.dynamicBannedMids], {42});
    final exported = SettingsBackup.prepareExPiliPlusForExport({}, oldData);
    expect(exported[LocalCacheKey.dynamicBannedMids], [42]);

    await Pref.setDynamicAuthorPermanentlyBlocked(42, false);
    expect(Pref.dynamicBannedUps, isEmpty);
    expect(cache.entries[LocalCacheKey.dynamicBannedMids], isEmpty);

    // A stale record must not restore a removed author when the ID list exists.
    cache.entries[LocalCacheKey.dynamicBannedUpList] = records;
    expect(Pref.dynamicBannedMids, isEmpty);
    expect(Pref.dynamicBannedUps, isEmpty);
    expect(
      SettingsBackup.prepareExPiliPlusLocalCacheForImport({
        ...oldData,
        LocalCacheKey.dynamicBannedMids: [],
      })[LocalCacheKey.dynamicBannedMids],
      isEmpty,
    );
  });
}
