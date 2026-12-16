import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/models/common/account_type.dart';
import 'package:ex_piliplus/pages/mine/controller.dart';
import 'package:ex_piliplus/services/desktop_watch_history.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/login_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:hive_ce/hive.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

abstract final class Accounts {
  static final mainRevision = ValueNotifier(0);
  static late final Box<LoginAccount> account;
  static final List<Account> accountMode = List.filled(
    AccountType.values.length,
    AnonymousAccount(),
  );
  static bool get isMainVip => Pref.userInfoCache?.vipStatus == 1;
  static bool get isVideoVip => main == video ? isMainVip : true;
  static Account get main => accountMode[AccountType.main.index];
  static Account get video => accountMode[AccountType.video.index];
  static Account get heartbeat => accountMode[AccountType.heartbeat.index];
  // An anonymous heartbeat with an otherwise signed-in session is incognito.
  // Guests can still choose to save search history locally.
  static Account? get anonymousSearchAccount =>
      !heartbeat.isLogin && accountMode.any((account) => account.isLogin)
      ? heartbeat
      : null;

  static Account get history {
    final heartbeat = Accounts.heartbeat;
    if (heartbeat is AnonymousAccount) {
      return Accounts.main;
    }
    return heartbeat;
  }
  // static set main(Account account) => set(AccountType.main, account);

  static Future<void> init() async {
    account = await Hive.openBox(
      'account',
      compactionStrategy: (int entries, int deletedEntries) {
        return deletedEntries > 2;
      },
    );
  }

  static Future<void> refresh() {
    for (final a in account.values) {
      for (final t in a.type) {
        accountMode[t.index] = a;
      }
    }
    _watchHistoryAccountChanged();
    mainRevision.value++;
    return Future.wait(
      (accountMode.toSet()..removeWhere((i) => i.activated)).map(
        Request.buvidActive,
      ),
    );
  }

  static Future<void> clear() async {
    await account.clear();
    for (int i = 0; i < AccountType.values.length; i++) {
      accountMode[i] = AnonymousAccount();
    }
    _watchHistoryAccountChanged();
    mainRevision.value++;
    await AnonymousAccount().delete();
    Request.buvidActive(AnonymousAccount());
  }

  static Future<void> deleteAll(Set<Account> accounts) async {
    final isLoginMain = Accounts.main.isLogin;
    for (int i = 0; i < AccountType.values.length; i++) {
      if (accounts.contains(accountMode[i])) {
        accountMode[i] = AnonymousAccount();
      }
    }
    _watchHistoryAccountChanged();
    mainRevision.value++;
    await Future.wait(accounts.map((i) => i.delete()));
    if (isLoginMain && !Accounts.main.isLogin) {
      await LoginUtils.onLogoutMain();
    }
  }

  static Future<void> set(
    AccountType key,
    Account account, {
    Account? previousAccount,
  }) async {
    // A temporary account leaves the previous account's saved role intact.
    final oldAccount = (previousAccount ?? accountMode[key.index])
      ..type.remove(key);
    accountMode[key.index] = account..type.add(key);
    if (key == AccountType.main || key == AccountType.heartbeat) {
      _watchHistoryAccountChanged();
    }
    if (key == AccountType.main) mainRevision.value++;
    await Future.wait([?account.onChange(), ?oldAccount.onChange()]);
    if (!account.activated) await Request.buvidActive(account);
    switch (key) {
      case AccountType.main:
        await (account.isLogin
            ? LoginUtils.onLoginMain()
            : LoginUtils.onLogoutMain());
        break;
      case AccountType.heartbeat:
        MineController.anonymity.value = !heartbeat.isLogin;
        break;
      default:
        break;
    }
  }

  static void useAnonymousHeartbeatForSession() {
    accountMode[AccountType.heartbeat.index] = AnonymousAccount();
    _watchHistoryAccountChanged();
  }

  static void _watchHistoryAccountChanged() {
    if (PlatformUtils.isDesktop) {
      DesktopWatchHistory.instance.accountChanged();
    }
  }

  @pragma("vm:prefer-inline")
  static Account get(AccountType key) {
    return accountMode[key.index];
  }

  static Future<void> importJsonAccount(Map<String, dynamic> json) async {
    final res = json.map(
      (key, value) => MapEntry(key, LoginAccount.fromJson(value)),
    );
    await Accounts.account.putAll(res);
    await Accounts.refresh();
    MineController.anonymity.value = !Accounts.heartbeat.isLogin;
    if (Accounts.main.isLogin) {
      await LoginUtils.onLoginMain();
    }
  }
}
