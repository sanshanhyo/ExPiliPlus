import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:yuri/http/api.dart';
import 'package:yuri/http/init.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/user.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/accounts/account.dart';
import 'package:yuri/utils/accounts/account_manager/account_mgr.dart';
import 'package:yuri/utils/global_data.dart';
import 'package:yuri/utils/login_utils.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:yuri/utils/utils.dart';

/// Wires Bilibili account roles only once the application storage is ready.
/// The network client can be used without loading a saved login.
abstract final class AccountBootstrap {
  static void initialize() {
    final interceptors = Request.dio.interceptors;
    if (interceptors.whereType<AccountManager>().isEmpty) {
      interceptors.add(AccountManager());
    }
    Accounts.refresh();
    LoginUtils.setWebCookie();

    if (Accounts.main.isLogin) {
      final cache = Pref.userInfoCache;
      final coin = cache?.mid == Accounts.main.mid ? cache?.money : null;
      if (coin == null) {
        _loadBalance();
      } else {
        GlobalData().coins = coin;
      }
    }
  }

  static Future<void> _loadBalance() async {
    final session = Accounts.mainSession;
    final res = await UserHttp.getCoin(account: session.account);
    if (!session.isCurrent) return;
    if (res case Success(:final response)) {
      GlobalData().coins = response;
    }
  }

  static Future<void> activateDevice(Account account) async {
    if (account.activated) return;
    account.activated = true;
    try {
      final String randPngEnd = base64.encode([
        ...Iterable<int>.generate(32, (_) => Utils.random.nextInt(256)),
        0,
        0,
        0,
        0,
        73,
        69,
        78,
        68,
        ...Iterable<int>.generate(4, (_) => Utils.random.nextInt(256)),
      ]);

      final jsonData = json.encode({
        '3064': 1,
        '39c8': '333.1387.fp.risk',
        '3c43': {
          'adca': 'Linux',
          'bfe9': randPngEnd.substring(randPngEnd.length - 50),
        },
      });

      await Request().post(
        Api.activateBuvidApi,
        data: {'payload': jsonData},
        options: Options(
          extra: {'account': account},
          contentType: Headers.jsonContentType,
        ),
      );
    } catch (_) {}
  }
}
