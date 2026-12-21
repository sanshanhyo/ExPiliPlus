import 'dart:io';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/api.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/utils/accounts/account_manager/account_mgr.dart';
import 'package:ex_piliplus/models/common/account_type.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

LoginAccount _login(String id, Set<AccountType> roles) => LoginAccount(
  BiliCookieJar.fromJson({'DedeUserID': id, 'bili_jct': 'test-only'}),
  null,
  null,
  roles,
  'test-device',
)..activated = true;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('expili-role-test-');
    Hive.init(root.path);
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    GStorage.localCache = await Hive.openBox('localCache');
    await Accounts.init();
    Request();
    Request.dio.interceptors
      ..clear()
      ..add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'code': 0,
                  'data': {'b_3': 'test-device', 'b_4': 'test-only'},
                },
              ),
            );
          },
        ),
      );
  });
  tearDownAll(() async {
    await Hive.close();
    await root.delete(recursive: true);
  });

  test(
    'same MID keeps persisted roles, notifications and temporary heartbeat',
    () async {
      final first = _login('101', {AccountType.main, AccountType.recommend});
      final other = _login('102', {AccountType.heartbeat, AccountType.video});
      await Accounts.account.putAll({'101': first, '102': other});
      await Accounts.refresh();
      final mainRevision = Accounts.mainRevision.value;
      final recommendRevision = Accounts.recommendRevision.value;
      final history = RequestOptions(path: Api.historyList);
      final video = RequestOptions(path: Api.ugcUrl);
      final previousHistory = AccountManager.retryRevision(history);
      final previousVideo = AccountManager.retryRevision(video);
      Accounts.useAnonymousHeartbeatForSession();
      final anonymousHistory = AccountManager.retryRevision(history);
      expect(anonymousHistory, isNot(previousHistory));
      expect(AccountManager.retryRevision(video), previousVideo);

      final refreshed = _login('101', {});
      final refreshedOther = _login('102', {});
      await Accounts.saveLogin(refreshed);
      await Accounts.saveLogin(refreshedOther);
      expect(AccountManager.retryRevision(history), isNot(anonymousHistory));
      expect(AccountManager.retryRevision(video), isNot(previousVideo));
      expect(Accounts.main, same(refreshed));
      expect(Accounts.get(AccountType.recommend), same(refreshed));
      expect(Accounts.mainRevision.value, mainRevision + 1);
      expect(Accounts.recommendRevision.value, recommendRevision + 1);
      expect(Accounts.video, same(refreshedOther));
      expect(Accounts.heartbeat, isA<AnonymousAccount>());
      expect(first.onChange(), isNull);
      expect(other.onChange(), isNull);
      await Accounts.leaveAnonymousHeartbeat();
      expect(Accounts.heartbeat, same(refreshedOther));

      await Accounts.account.close();
      final saved = await Hive.openBox<LoginAccount>('account');
      expect(saved.get('101')!.type, {AccountType.main, AccountType.recommend});
      expect(saved.get('102')!.type, {
        AccountType.heartbeat,
        AccountType.video,
      });
    },
  );
}
