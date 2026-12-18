import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/user.dart';
import 'package:ex_piliplus/pages/mine/controller.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/coin_balance_refresh_coordinator.dart';
import 'package:ex_piliplus/utils/global_data.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:get/get.dart';

abstract final class CoinBalanceRefresh {
  static final _coordinator = CoinBalanceRefreshCoordinator(
    currentAccount: () => Accounts.main.isLogin ? Accounts.main : null,
    currentBalance: () => GlobalData().coins,
    recheckDelay: const Duration(seconds: 2),
    readBalance: () async {
      final result = await UserHttp.getCoin();
      return switch (result) {
        Success(:final response) => response,
        _ => null,
      };
    },
    applyBalance: (balance) async {
      final mid = Accounts.main.mid;
      GlobalData().coins = balance;

      if (Get.isRegistered<MineController>()) {
        final info = Get.find<MineController>().userInfo;
        if (info.value.mid == mid) {
          info.value.money = balance.toDouble();
          info.refresh();
        }
      }

      final cached = Pref.userInfoCache;
      if (cached?.mid == mid) {
        cached!.money = balance.toDouble();
        await GStorage.userInfo.put('userInfoCache', cached);
      }
    },
  );

  /// Fetches the main account balance without assuming a submission succeeded.
  static Future<num?> refresh() => _coordinator.refresh();
}
