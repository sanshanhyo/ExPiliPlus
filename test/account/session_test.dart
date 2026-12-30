import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/account/session.dart';
import 'package:yuri/account/sign_out.dart';
import 'package:yuri/utils/coin_balance_refresh_coordinator.dart';

void main() {
  test('an old A response cannot update a later A login', () async {
    final a = Object();
    var owner = a;
    var revision = 1;
    final session = AccountSession.capture(() => owner, () => revision);
    final pending = Completer<String>();
    final result = session.read((account) {
      expect(account, same(a));
      return pending.future;
    });
    owner = Object();
    revision++;
    expect(session.isCurrent, isFalse);
    owner = a;
    revision++;
    pending.complete('stale');
    expect(await result, isNull);
    expect(await session.read((_) => fail('stale request started')), isNull);
    expect(
      await AccountSession.capture(
        () => owner,
        () => revision,
      ).read((_) async => 'current'),
      'current',
    );
  });

  test('a replaced account is stale even before the revision advances', () {
    var owner = Object();
    final session = AccountSession.capture(() => owner, () => 0);
    owner = Object();
    expect(session.isCurrent, isFalse);
  });

  test('native writes are ordered and skip obsolete generations', () async {
    final queue = SessionWriteQueue();
    final owner = Object();
    var revision = 1;
    AccountSession<Object> current() =>
        AccountSession.capture(() => owner, () => revision);
    final running = Completer<void>();
    final release = Completer<void>();
    final writes = <int>[];
    final first = queue.schedule(current(), (_) async {
      running.complete();
      await release.future;
      writes.add(1);
    });
    await running.future;
    final stale = queue.schedule(current(), (_) async => writes.add(2));
    revision++;
    final fresh = queue.schedule(current(), (_) async => writes.add(3));
    expect(writes, isEmpty);
    release.complete();
    await Future.wait([first, stale, fresh]);
    expect(writes, [1, 3]);
    await expectLater(
      queue.schedule(
        current(),
        (_) async => throw StateError('platform error'),
      ),
      throwsStateError,
    );
    await queue.schedule(current(), (_) async => writes.add(4));
    expect(writes.last, 4);
  });

  test(
    'balance refresh does not coalesce across account generations',
    () async {
      final owner = Object();
      var revision = 1;
      final balance = Completer<num?>();
      final applied = <num>[];
      final coordinator = CoinBalanceRefreshCoordinator(
        currentAccount: () => owner,
        currentRevision: () => revision,
        readBalance: () => revision == 1 ? balance.future : Future.value(2),
        applyBalance: applied.add,
      );
      final first = coordinator.refresh();
      revision += 2;
      expect(await coordinator.refresh(), 2);
      balance.complete(1);
      expect(await first, isNull);
      expect(applied, [2]);
    },
  );

  test(
    'remote sign out affects only selected sessions that succeeded',
    () async {
      final called = <int>[];
      final local = <int>{1, 2, 3, 4, 5};
      final outcome = await signOutAccounts<int>(
        selected: [2, 3, 3, 4, 5],
        isCurrent: local.contains,
        removeLocal: (removed) async => local.removeAll(removed),
        revoke: (id) async {
          called.add(id);
          if (id == 3) return 'server error';
          if (id == 4) throw StateError('sensitive details');
          return null;
        },
        failureMessage: 'offline',
      );
      expect(called, [2, 3, 4, 5]);
      expect(outcome.failures, {3: 'server error', 4: 'offline'});
      expect(outcome.removed, {2, 5});
      expect(local, {1, 3, 4});
    },
  );

  test('replaced sessions survive delayed remote logout', () async {
    final local = <int>{1, 2};
    final outcome = await signOutAccounts<int>(
      selected: [1, 2, 3],
      isCurrent: local.contains,
      removeLocal: (removed) async => local.removeAll(removed),
      revoke: (id) async {
        if (id == 2) local.remove(1);
        return null;
      },
      failureMessage: 'offline',
    );
    expect(outcome.removed, {2});
  });

  test('local only removes selected accounts without remote calls', () async {
    final local = <int>{1, 2, 3};
    final result = await signOutAccounts<int>(
      selected: [2, 3],
      isCurrent: local.contains,
      removeLocal: (removed) async => local.removeAll(removed),
      failureMessage: 'offline',
    );
    expect(result.failures, isEmpty);
    expect(local, {1});
  });
}
