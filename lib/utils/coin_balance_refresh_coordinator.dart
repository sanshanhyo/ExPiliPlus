import 'dart:async';

/// Refreshes one account at a time and discards results after an account switch.
class CoinBalanceRefreshCoordinator {
  CoinBalanceRefreshCoordinator({
    required this.currentAccount,
    required this.readBalance,
    required this.applyBalance,
    this.currentBalance,
    this.recheckDelay,
  });

  final Object? Function() currentAccount;
  final Future<num?> Function() readBalance;
  final FutureOr<void> Function(num balance) applyBalance;
  final num? Function()? currentBalance;
  final Duration? recheckDelay;
  Object? _pendingAccount;
  Future<num?>? _pending;
  int _generation = 0;

  Future<num?> refresh() {
    final account = currentAccount();
    if (account == null) return Future.value();
    if (identical(account, _pendingAccount) && _pending != null) {
      return _pending!;
    }
    _pendingAccount = account;
    final task = _refresh(account, ++_generation);
    _pending = task;
    unawaited(
      task.whenComplete(() {
        if (identical(_pending, task)) {
          _pending = null;
          _pendingAccount = null;
        }
      }),
    );
    return task;
  }

  Future<num?> _refresh(Object account, int generation) async {
    num? latest;
    try {
      final previous = currentBalance?.call();
      final balance = await readBalance();
      if (generation != _generation ||
          !identical(account, currentAccount()) ||
          balance == null ||
          !balance.isFinite ||
          balance < 0) {
        return null;
      }
      await applyBalance(balance);
      latest = balance;
      final delay = recheckDelay;
      if (delay != null && previous != null && balance == previous) {
        await Future<void>.delayed(delay);
        if (generation != _generation ||
            !identical(account, currentAccount())) {
          return null;
        }
        final rechecked = await readBalance();
        if (generation != _generation ||
            !identical(account, currentAccount())) {
          return null;
        }
        if (rechecked != null && rechecked.isFinite && rechecked >= 0) {
          await applyBalance(rechecked);
          latest = rechecked;
        }
      }
      return latest;
    } catch (_) {
      // A balance lookup must not change the outcome of a prediction request.
      return latest;
    }
  }
}
