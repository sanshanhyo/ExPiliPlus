import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:yuri/http/api.dart';
import 'package:yuri/http/init.dart';
import 'package:yuri/models/common/account_type.dart';
import 'package:yuri/models/user/info.dart';
import 'package:yuri/services/account_service.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/accounts/account.dart';
import 'package:yuri/utils/global_data.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_pref.dart';

class _Login extends LoginAccount {
  _Login(String id) : super(
    BiliCookieJar.fromJson({'DedeUserID': id, 'bili_jct': 'test-only'}),
    null, null, {}, 'test-device',
  ) {
    activated = true;
  }

  @override
  Future<void>? onChange() => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('failed profile request never exposes previous account data', () async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
    GStorage.regAdapter();
    GStorage.userInfo = await Hive.openBox<UserInfoData>('userInfo', bytes: Uint8List(0));
    addTearDown(Hive.close);
    Request();
    addTearDown(() => Request.dio.close(force: true));
    final requested = <Object?>[];
    Request.dio.interceptors
      ..clear()
      ..add(InterceptorsWrapper(onRequest: (options, handler) {
        if (options.path == Api.userInfo) {
          requested.add(options.extra['account']);
        }
        handler.resolve(Response(
          requestOptions: options,
          statusCode: 503,
          data: {'code': -1, 'message': 'offline'},
        ));
      }));
    final first = _Login('101')..type.add(AccountType.main);
    final second = _Login('202');
    Accounts.accountMode[AccountType.main.index] = first;
    await GStorage.userInfo.put(
      'userInfoCache',
      UserInfoData(mid: 101, face: 'old', vipStatus: 1, money: 42),
    );
    GlobalData().coins = 42;
    final service = AccountService()..onInit();
    addTearDown(service.onClose);
    expect(service.face.value, 'old');
    expect(Accounts.isMainVip, isTrue);
    final switchAccount = Accounts.set(AccountType.main, second);
    expect(GlobalData().coins, isNull);
    expect(Pref.userInfoCache, isNull);
    await switchAccount;
    expect(requested.single, same(second));
    expect(Accounts.main, same(second));
    expect(service.face.value, isEmpty);
    expect(Accounts.isMainVip, isFalse);
    expect(GlobalData().coins, isNull);
    expect(Pref.userInfoCache, isNull);
    expect(GStorage.userInfo.get('userInfoCache')?.mid, 101);
  });
}
