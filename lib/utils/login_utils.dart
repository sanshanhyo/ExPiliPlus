import 'dart:async' show unawaited;
import 'dart:io' show Platform;

import 'package:yuri/account/session.dart';
import 'package:yuri/utils/global_data.dart';
import 'package:yuri/common/widgets/floating_notice.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/user.dart';
import 'package:yuri/services/app_webview_environment.dart';
import 'package:yuri/services/account_service.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/accounts/account.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/linux_cookie_manager.dart';
import 'package:yuri/utils/request_utils.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:yuri/utils/utils.dart';
import 'package:collection/collection.dart';
import 'package:crypto/crypto.dart' show Digest;
import 'package:flutter_inappwebview/flutter_inappwebview.dart' as web;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

abstract final class LoginUtils {
  static final _loginNotice = NoticeChannel();
  static final _webWrites = SessionWriteQueue();
  // Only names are retained. Cookies themselves remain in the account jar.
  static Set<String> _websiteCookieNames = {};

  static Future<void> setWebCookie() =>
      _webWrites.schedule(Accounts.mainSession, _writeWebCookie);

  static Future<void> _writeWebCookie(Account account) async {
    if (Platform.isLinux) return;
    final cookies = account.cookieJar.toList();
    final webManager = web.CookieManager.instance(
      webViewEnvironment: AppWebViewEnvironment.current,
    );
    final names = cookies.map((cookie) => cookie.name).toSet();
    // A later account may omit a cookie the previous profile supplied.
    // Keep third-party cookies untouched and clear only Bilibili profile keys.
    final stale = _websiteCookieNames.difference(names);
    _websiteCookieNames.addAll(names);
    await Future.wait([
      for (final name in stale)
        webManager.deleteCookie(
          url: web.WebUri('https://www.bilibili.com'),
          domain: '.bilibili.com',
          name: name,
        ),
    ]);
    _websiteCookieNames = names;
    await Future.wait(
      cookies.map(
        (cookie) => webManager.setCookie(
          url: web.WebUri(
            '${Platform.isWindows ? 'https://' : ''}${cookie.domain}',
          ),
          name: cookie.name,
          value: cookie.value,
          path: cookie.path ?? '/',
          domain: cookie.domain,
          isSecure: cookie.secure,
          isHttpOnly: cookie.httpOnly,
        ),
      ),
    );
  }

  static Future<void> onLoginMain() async {
    final session = Accounts.mainSession;
    final account = session.account;
    final res = await session.read((a) => UserHttp.userInfo(account: a));
    if (res == null || !session.isCurrent) return;
    if (res case Success(:final response)) {
      if (response.isLogin == true && response.mid != account.mid) return;
      unawaited(setWebCookie());
      RequestUtils.syncHistoryStatus();
      if (response.isLogin == true) {
        final accountService = Get.find<AccountService>()
          ..face.value = response.face ?? '';

        if (accountService.isLogin.value) {
          accountService.isLogin.refresh();
        } else {
          accountService.isLogin.value = true;
        }

        SmartDialog.showToast(Get.context!.l10n.loginMainAccountSucceeded);
        if (response != Pref.userInfoCache) {
          await GStorage.userInfo.put('userInfoCache', response);
        }
      }
    } else {
      // 获取用户信息失败
      final errMsg = res.toString();
      if (errMsg == '账号未登录') {
        if (account is! LoginAccount || !Accounts.isStored(account)) return;
        final deletion = Accounts.deleteAll({account});
        final loggedOut = Accounts.mainSession;
        await deletion;
        if (!loggedOut.isCurrent || loggedOut.account.isLogin) return;
        final overlay = Get.key.currentState?.overlay;
        if (overlay != null && overlay.mounted) {
          _loginNotice.show(
            overlay,
            duration: const Duration(seconds: 8),
            notice: FloatingNotice(
              icon: Icons.warning_amber_rounded,
              message: overlay.context.l10n.loginCookieFailed(errMsg),
            ),
          );
        }
      } else if (Get.context != null) {
        SmartDialog.showToast(errMsg);
      }
    }
  }

  static Future<void> onLogoutMain() {
    GlobalData().coins = null;
    Get.find<AccountService>()
      ..face.value = ''
      ..isLogin.value = false;

    return Future.wait([
      _webWrites.schedule(Accounts.mainSession, (_) async {
        if (Platform.isLinux) {
          await LinuxCookieManager.deleteAllCookies();
        } else {
          await web.CookieManager.instance(
            webViewEnvironment: AppWebViewEnvironment.current,
          ).deleteAllCookies();
          _websiteCookieNames.clear();
        }
      }),
      GStorage.userInfo.delete('userInfoCache'),
    ]);
  }

  static String generateBuvid() {
    final md5Str = Digest(
      List.generate(16, (_) => Utils.random.nextInt(256)),
    ).toString().toUpperCase();
    return 'XY${md5Str[2]}${md5Str[12]}${md5Str[22]}$md5Str';
  }

  // static String getUUID() {
  //   return const Uuid().v4().replaceAll('-', '');
  // }

  // static String generateBuvid() {
  //   String uuid = getUUID() + getUUID();
  //   return 'XY${uuid.substring(0, 35).toUpperCase()}';
  // }

  static String genDeviceId() {
    // https://github.com/bilive/bilive_client/blob/2873de0532c54832f5464a4c57325ad9af8b8698/bilive/lib/app_client.ts#L62
    final time = DateTime.now();

    final List<int> bytes = [
      ...Iterable.generate(16, (_) => Utils.random.nextInt(256)),
      _dec2bcd(time.year ~/ 100),
      _dec2bcd(time.year % 100),
      _dec2bcd(time.month),
      _dec2bcd(time.day),
      _dec2bcd(time.hour),
      _dec2bcd(time.minute),
      _dec2bcd(time.second),
      ...Iterable.generate(8, (_) => Utils.random.nextInt(256)),
    ];
    final check = (bytes.sum & 0xFF).toRadixString(16).padLeft(2, '0');

    return Digest(bytes).toString() + check;
  }

  static int _dec2bcd(int dec) {
    assert(0 <= dec && dec < 100);
    return ((dec ~/ 10) << 4) | (dec % 10);
  }
}
