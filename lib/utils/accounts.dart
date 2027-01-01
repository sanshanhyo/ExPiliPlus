import 'package:yuri/account/session.dart';
import 'package:yuri/account/account_bootstrap.dart';
import 'package:yuri/models/common/account_type.dart';
import 'package:yuri/pages/mine/controller.dart';
import 'package:yuri/services/desktop_watch_history.dart';
import 'package:yuri/utils/accounts/account.dart';
import 'package:yuri/utils/global_data.dart';
import 'package:yuri/utils/login_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:hive_ce/hive.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

abstract final class Accounts {
  static AccountSession<Account> get mainSession =>
      AccountSession.capture(() => main, () => mainRevision.value);

  static AccountSession<Account> get historySession => AccountSession.capture(
    () => history,
    () => (_heartbeatRevision, heartbeat.isLogin ? null : mainRevision.value),
  );

  static bool isStored(LoginAccount login) =>
      identical(account.get(login.mid.toString()), login);

  // Includes heartbeat-only and incognito changes, even for the same MID.
  static final libraryRevision = ValueNotifier(0);
  static final mainRevision = ValueNotifier(0);
  static final recommendRevision = ValueNotifier(0);
  static int _heartbeatRevision = 0;
  static int _videoRevision = 0;

  static int revisionFor(AccountType role) => switch (role) {
    AccountType.main => mainRevision.value,
    AccountType.recommend => recommendRevision.value,
    AccountType.heartbeat => _heartbeatRevision,
    AccountType.video => _videoRevision,
  };

  // The temporary override must not remove the persisted heartbeat role.
  static LoginAccount? _suspendedHeartbeat;

  static late Box<LoginAccount> account;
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

  static Future<void> init({bool crashRecovery = true}) async {
    account = await Hive.openBox(
      'account',
      crashRecovery: crashRecovery,
      compactionStrategy: (int entries, int deletedEntries) {
        return deletedEntries > 2;
      },
    );
  }

  /// Save a replacement login without erasing its assignments. An anonymous
  /// session may hide a persisted heartbeat role from [accountMode].
  static Future<void> saveLogin(LoginAccount replacement) async {
    final key = replacement.mid.toString();
    final previous = account.get(key);
    if (previous != null) replacement.type.addAll(previous.type);
    final assigned = AccountType.values
        .where(
          (type) => get(type).mid == replacement.mid,
        )
        .toList();
    replacement.type.addAll(assigned);
    await account.put(key, replacement);
    if (!identical(previous, replacement)) previous?.retire();
    if (_suspendedHeartbeat?.mid == replacement.mid) {
      _suspendedHeartbeat = replacement;
    }
    for (final type in assigned) {
      accountMode[type.index] = replacement;
    }
    if (assigned.contains(AccountType.heartbeat)) _heartbeatRevision++;
    if (assigned.contains(AccountType.video)) _videoRevision++;
    if (assigned.contains(AccountType.main)) mainRevision.value++;
    if (assigned.contains(AccountType.recommend)) recommendRevision.value++;
    _watchHistoryAccountChanged();
  }

  static void _publishMainChange(Account previous) {
    // Invalidate before notifying listeners, even when fetching the new
    // profile later fails. A refreshed token for the same MID keeps its coins.
    if (previous.isLogin && previous.mid != main.mid) GlobalData().coins = null;
    mainRevision.value++;
  }

  static Future<void> refresh() {
    final previousMain = main;
    final suspended = _suspendedHeartbeat;
    accountMode.fillRange(0, accountMode.length, AnonymousAccount());
    for (final a in account.values) {
      for (final t in a.type) {
        accountMode[t.index] = a;
      }
    }
    // A merged account import can replace an object without changing its MID.
    if (suspended != null &&
        heartbeat is LoginAccount &&
        heartbeat == suspended) {
      _suspendedHeartbeat = heartbeat as LoginAccount;
      accountMode[AccountType.heartbeat.index] = AnonymousAccount();
    } else {
      _suspendedHeartbeat = null;
    }
    _watchHistoryAccountChanged();
    _heartbeatRevision++;
    _videoRevision++;
    _publishMainChange(previousMain);
    recommendRevision.value++;
    return Future.wait(
      (accountMode.toSet()..removeWhere((i) => i.activated)).map(
        AccountBootstrap.activateDevice,
      ),
    );
  }

  static Future<void> clear() async {
    final previousMain = main;
    _suspendedHeartbeat = null;
    await account.clear();
    for (int i = 0; i < AccountType.values.length; i++) {
      accountMode[i] = AnonymousAccount();
    }
    _watchHistoryAccountChanged();
    _heartbeatRevision++;
    _videoRevision++;
    _publishMainChange(previousMain);
    recommendRevision.value++;
    await AnonymousAccount().delete();
    AccountBootstrap.activateDevice(AnonymousAccount());
  }

  static Future<void> deleteAll(Set<Account> accounts) async {
    // LoginAccount equality uses the MID, but re-login replaces the object.
    accounts = accounts.where((a) => a is! LoginAccount || isStored(a)).toSet();
    if (accounts.isEmpty) return;
    final previousMain = main;
    final removesMain = main.isLogin && accounts.contains(main);
    final removesRecommendation = accounts.contains(get(AccountType.recommend));
    if (accounts.contains(_suspendedHeartbeat)) _suspendedHeartbeat = null;
    for (int i = 0; i < AccountType.values.length; i++) {
      if (accounts.contains(accountMode[i])) {
        if (i == AccountType.heartbeat.index) _heartbeatRevision++;
        if (i == AccountType.video.index) _videoRevision++;
        accountMode[i] = AnonymousAccount();
      }
    }
    _watchHistoryAccountChanged();
    if (removesMain) _publishMainChange(previousMain);
    final session = mainSession;
    if (removesRecommendation) recommendRevision.value++;
    await Future.wait(accounts.map((i) => i.delete()));
    if (removesMain && session.isCurrent && !main.isLogin) {
      await LoginUtils.onLogoutMain();
    }
  }

  static Future<void> set(AccountType key, Account account) async {
    Account? previousAccount;
    if (key == AccountType.heartbeat) {
      previousAccount = _suspendedHeartbeat;
      _suspendedHeartbeat = null;
    }
    final oldAccount = (previousAccount ?? accountMode[key.index])
      ..type.remove(key);
    accountMode[key.index] = account..type.add(key);
    if (key == AccountType.heartbeat) _heartbeatRevision++;
    if (key == AccountType.video) _videoRevision++;
    if (key == AccountType.main || key == AccountType.heartbeat) {
      _watchHistoryAccountChanged();
    }
    if (key == AccountType.main) _publishMainChange(oldAccount);
    if (key == AccountType.recommend) recommendRevision.value++;
    final session = mainSession;
    await Future.wait([?account.onChange(), ?oldAccount.onChange()]);
    if (!account.activated) await AccountBootstrap.activateDevice(account);
    switch (key) {
      case AccountType.main:
        if (!session.isCurrent || !identical(account, session.account)) return;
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
    _heartbeatRevision++;
    if (heartbeat case final LoginAccount current) {
      _suspendedHeartbeat = current;
    }
    accountMode[AccountType.heartbeat.index] = AnonymousAccount();
    _watchHistoryAccountChanged();
  }

  /// Returning from a temporary override is a memory-only change. A permanent
  /// anonymous role has no former owner, so explicitly switching it off uses
  /// the main account as before.
  static Future<void> leaveAnonymousHeartbeat() async {
    final previous = _suspendedHeartbeat;
    _suspendedHeartbeat = null;
    if (previous != null &&
        previous.type.contains(AccountType.heartbeat) &&
        identical(account.get(previous.mid.toString()), previous)) {
      accountMode[AccountType.heartbeat.index] = previous;
      _heartbeatRevision++;
      MineController.anonymity.value = false;
      _watchHistoryAccountChanged();
      return;
    }
    if (!heartbeat.isLogin) await set(AccountType.heartbeat, main);
  }

  static void _watchHistoryAccountChanged() {
    libraryRevision.value++;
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
