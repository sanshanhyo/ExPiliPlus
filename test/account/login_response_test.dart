import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:yuri/http/api.dart';
import 'package:yuri/http/init.dart';
import 'package:yuri/models/common/account_type.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/accounts/account.dart';
import 'package:yuri/utils/global_data.dart';
import 'package:yuri/utils/login_utils.dart';
import 'package:yuri/utils/storage.dart';

LoginAccount _login(String mid) => LoginAccount(
  BiliCookieJar.fromJson({'DedeUserID': mid, 'bili_jct': 'test-only'}),
  null,
  null,
  {AccountType.main},
  'test-device',
)..activated = true;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('delayed login cannot write coins or trigger profile side effects after A → B → A', () async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.localCache = await Hive.openBox('localCache', bytes: Uint8List(0));
    addTearDown(Hive.close);
    Request();
    addTearDown(() => Request.dio.close(force: true));
    final dispatched = Completer<Object?>();
    final response = Completer<void>();
    Request.dio.interceptors
      ..clear()
      ..add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            if (options.path != Api.userInfo) {
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'code': 0,
                    'data': {'b_3': 'test-device', 'b_4': 'test-device'},
                  },
                ),
              );
              return;
            }
            dispatched.complete(options.extra['account']);
            await response.future;
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'code': 0,
                  'data': {'isLogin': true, 'mid': 101, 'money': 42},
                },
              ),
            );
          },
        ),
      );

    void assign(LoginAccount account) {
      Accounts.accountMode[AccountType.main.index] = account;
      Accounts.mainRevision.value++;
    }

    final original = _login('101');
    assign(original);
    GlobalData().coins = 4;
    final login = LoginUtils.onLoginMain();
    expect(await dispatched.future, same(original));
    assign(_login('202'));
    assign(original);
    response.complete();
    await login;
    expect(GlobalData().coins, 4);
    expect(Accounts.main, same(original));
  });
}
