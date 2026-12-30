import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:yuri/features/home/home_tabs.dart';
import 'package:yuri/models/common/home_tab_type.dart';
import 'package:yuri/models/user/info.dart';
import 'package:yuri/pages/home/controller.dart';
import 'package:yuri/services/account_service.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'tab recovery keeps order, skips obsolete values and never returns empty',
    () {
      const defaults = ['a', 'b', 'c'];
      for (final value in [
        null,
        false,
        '1',
        [],
        [-1, 5, null],
      ]) {
        expect(resolveHomeTabs(value, defaults), defaults);
      }
      final entries = [2, 0, null, '1', 0, 10];
      expect(resolveHomeTabs(entries, defaults), ['c', 'a']);
      expect(entries, [2, 0, null, '1', 0, 10]);
    },
  );

  setUpAll(() async {
    GStorage.setting = await Hive.openBox<dynamic>(
      'setting',
      bytes: Uint8List(0),
    );
    GStorage.userInfo = await Hive.openBox<UserInfoData>(
      'userinfo',
      bytes: Uint8List(0),
    );
    await GStorage.setting.putAll({
      SettingBoxKey.tabBarSort: [999, 2, 1, 2],
      SettingBoxKey.hideTopBar: false,
      SettingBoxKey.enableSearchWord: false,
    });
  });
  tearDownAll(Hive.close);

  testWidgets(
    'Get.delete disposes the active tab animation before recreation',
    (tester) async {
      Get.testMode = true;
      addTearDown(Get.reset);
      Get.put(AccountService());
      for (var i = 0; i < 2; i++) {
        final home = Get.put(HomeController());
        expect(home.tabs, [HomeTabType.hot, HomeTabType.rcmd]);
        expect(home.tabController.index, 1);
        home.tabController.animateTo(0, duration: const Duration(seconds: 1));
        await tester.pump(const Duration(milliseconds: 50));
        expect(home.tabController.indexIsChanging, isTrue);
        Get.delete<HomeController>();
        expect(home.isClosed, isTrue);
        expect(home.tabController.animation, isNull);
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
    },
  );
}
