import 'dart:async';

import 'package:ex_piliplus/utils/coin_balance_refresh_coordinator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'updates a decimal balance and coalesces simultaneous refreshes',
    () async {
      final account = Object();
      final response = Completer<num?>();
      var requests = 0;
      num? displayed;
      final coordinator = CoinBalanceRefreshCoordinator(
        currentAccount: () => account,
        readBalance: () {
          requests++;
          return response.future;
        },
        applyBalance: (value) => displayed = value,
      );
      final first = coordinator.refresh();
      final second = coordinator.refresh();
      response.complete(123.4);
      expect(await first, 123.4);
      expect(await second, 123.4);
      expect(displayed, 123.4);
      expect(requests, 1);
    },
  );

  test('discards a result after logout or an account switch', () async {
    Object? account = Object();
    final response = Completer<num?>();
    var applied = false;
    final coordinator = CoinBalanceRefreshCoordinator(
      currentAccount: () => account,
      readBalance: () => response.future,
      applyBalance: (_) => applied = true,
    );
    final refresh = coordinator.refresh();
    account = Object();
    response.complete(25);
    expect(await refresh, isNull);
    expect(applied, isFalse);
  });

  test(
    'does not request an anonymous account or replace balance on error',
    () async {
      Object? account;
      var requests = 0;
      var applied = false;
      final coordinator = CoinBalanceRefreshCoordinator(
        currentAccount: () => account,
        readBalance: () {
          requests++;
          return Future.error(StateError('offline'));
        },
        applyBalance: (_) => applied = true,
      );
      expect(await coordinator.refresh(), isNull);
      expect(requests, 0);
      account = Object();
      expect(await coordinator.refresh(), isNull);
      expect(requests, 1);
      expect(applied, isFalse);
    },
  );

  test(
    'a new account can refresh while the old account request is pending',
    () async {
      var account = Object();
      final firstResponse = Completer<num?>();
      var requests = 0;
      num? displayed;
      final coordinator = CoinBalanceRefreshCoordinator(
        currentAccount: () => account,
        readBalance: () {
          requests++;
          return requests == 1 ? firstResponse.future : Future.value(10.5);
        },
        applyBalance: (value) => displayed = value,
      );
      final first = coordinator.refresh();
      account = Object();
      expect(await coordinator.refresh(), 10.5);
      firstResponse.complete(999);
      expect(await first, isNull);
      expect(displayed, 10.5);
    },
  );

  test('rechecks an unchanged balance after settlement delay', () async {
    final account = Object();
    var requests = 0;
    num displayed = 100.5;
    final coordinator = CoinBalanceRefreshCoordinator(
      currentAccount: () => account,
      currentBalance: () => displayed,
      recheckDelay: Duration.zero,
      readBalance: () => Future.value(++requests == 1 ? 100.5 : 90.5),
      applyBalance: (value) => displayed = value,
    );
    expect(await coordinator.refresh(), 90.5);
    expect(displayed, 90.5);
    expect(requests, 2);
  });

  test('does not recheck a balance which already changed', () async {
    final account = Object();
    var requests = 0;
    num displayed = 100.5;
    final coordinator = CoinBalanceRefreshCoordinator(
      currentAccount: () => account,
      currentBalance: () => displayed,
      recheckDelay: Duration.zero,
      readBalance: () {
        requests++;
        return Future.value(90.5);
      },
      applyBalance: (value) => displayed = value,
    );
    expect(await coordinator.refresh(), 90.5);
    expect(requests, 1);
  });
}
