import 'dart:async';

import 'package:yuri/models_new/history/history.dart';
import 'package:yuri/models_new/history/list.dart';
import 'package:yuri/services/desktop_watch_history.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:flutter_test/flutter_test.dart';

HistoryItemModel _item(
  int aid,
  int progress, {
  int? cid,
  int? part,
  int? episode,
  int? viewAt,
}) => HistoryItemModel(
  history: History(
    oid: aid,
    cid: cid,
    page: part,
    epid: episode,
    business: episode == null ? 'archive' : 'pgc',
  ),
  kid: aid,
  progress: progress,
  duration: 120,
  viewAt: viewAt,
);

void main() {
  test('mobile duplicate shelves share history and invalidate requests on last removal', () async {
    int? mid = 17;
    final pending = Completer<List<HistoryItemModel>>();
    final requested = <int>[];
    final history = DesktopWatchHistory(
      accountId: () => mid,
      fetch: (id, _, _) async {
        requested.add(id);
        return id == 17 ? pending.future : [_item(id, 5)..title = 'current'];
      },
    );
    addTearDown(history.dispose);
    expect(history.mobileListening, isFalse);
    history
      ..retainMobileShelf()
      ..retainMobileShelf();
    expect(requested, [17]);
    final first = history.refresh();
    history.releaseMobileShelf();
    expect(history.mobileListening, isTrue);
    history.releaseMobileShelf();
    expect(history.mobileListening, isFalse);
    pending.complete([_item(17, 3)..title = 'stale']);
    await first;
    expect(history.resumableVideos, isEmpty);
    mid = 18;
    Accounts.libraryRevision.value++;
    expect(requested, [17]);
    history.retainMobileShelf();
    await history.refresh();
    expect(history.resumableVideos.single.title, 'current');
    mid = null;
    Accounts.libraryRevision.value++;
    expect(history.resumableVideos, isEmpty);
    expect(requested, [17, 18]);
    history.releaseMobileShelf();
  });

  test('mobile history revalidates a same-account revision and observes new videos on return', () async {
    var calls = 0;
    final history = DesktopWatchHistory(
      accountId: () => 7,
      fetch: (_, _, _) async {
        calls++;
        return [_item(calls, 12, cid: 9)..title = 'item $calls'];
      },
    );
    addTearDown(history.dispose);
    history.retainMobileShelf();
    await history.refresh();
    expect(history.resumableVideos.single.title, 'item 1');
    Accounts.libraryRevision.value++;
    expect(history.resumableVideos, isEmpty);
    await history.refresh();
    expect(history.resumableVideos.single.title, 'item 2');
    history.updateFromPlayback(
      mid: 7,
      key: 'av:3',
      cid: 9,
      progress: 40,
      duration: 120,
    );
    expect(calls, 2);
    await history.refresh();
    expect(history.resumableVideos.single.title, 'item 3');
    expect(history.resumableVideos.single.playbackProgress, 40000);
    history.releaseMobileShelf();
    expect(history.resumableVideos, isEmpty);
  });

  test(
    'resume shelf follows local progress, deletion and account changes',
    () async {
      int? mid = 7;
      final history = DesktopWatchHistory(
        accountId: () => mid,
        fetch: (_, _, _) async => [
          _item(1, 22, cid: 11)..title = 'A',
          _item(2, -1)..title = 'B',
          _item(3, 0)..title = 'C',
          _item(4, 37)..title = 'D',
          _item(5, 48),
        ],
      );
      addTearDown(history.dispose);
      await history.refresh();
      expect(history.resumableVideos.map((e) => e.title), ['A', 'D']);
      history.updateFromPlayback(
        mid: 7,
        key: 'av:1',
        cid: 11,
        progress: 88,
        duration: 120,
      );
      expect(history.resumableVideos.first.playbackProgress, 88000);
      history.historyDeleted(7, ids: 'archive_4');
      expect(history.resumableVideos.single.title, 'A');
      mid = 12;
      expect(history.resumableVideos, isEmpty);
      mid = 7;
      history.updateFromPlayback(
        mid: 7,
        key: 'av:1',
        cid: 12,
        progress: 65,
        duration: 120,
      );
      expect(history.resumableVideos, isEmpty);
    },
  );

  test('archive keys agree across AV and BV, and episodes stay separate', () {
    expect(desktopWatchHistoryKey(aid: 170001), 'av:170001');
    expect(desktopWatchHistoryKey(bvid: 'BV17x411w7KC'), 'av:170001');
    expect(desktopWatchHistoryKey(episodeId: 170001), 'ep:170001');
    expect(desktopWatchHistoryKey(bvid: 'invalid BV'), isNull);
  });

  test(
    'coalesces requests, uses the existing cursor and throttles revisits',
    () async {
      final cursors = <(int, int?, int?)>[];
      var now = DateTime(2026);
      final history = DesktopWatchHistory(
        accountId: () => 20,
        now: () => now,
        fetch: (mid, max, viewAt) async {
          cursors.add((mid, max, viewAt));
          return max == null
              ? List.generate(30, (i) => _item(i + 1, 30, viewAt: 100 - i))
              : [_item(35, -1)];
        },
      );
      addTearDown(history.dispose);

      final initial = history.refresh();
      expect(history.refresh(), same(initial));
      await initial;
      await history.refresh();
      expect(cursors, [(20, null, null), (20, 30, 71)]);
      expect(history.progressFor('av:1'), (fraction: 0.25, finished: false));
      expect(history.progressFor('av:35'), (fraction: 1.0, finished: true));
      now = now.add(const Duration(minutes: 3));
      await history.refresh();
      expect(cursors.length, 4);
    },
  );

  test(
    'never displays another account or publishes a stale response',
    () async {
      int? mid = 20;
      final stale = Completer<List<HistoryItemModel>>();
      final requested = <int>[];
      final history = DesktopWatchHistory(
        accountId: () => mid,
        fetch: (account, _, _) async {
          requested.add(account);
          return account == 20 ? stale.future : [_item(2, 30)];
        },
      );
      addTearDown(history.dispose);

      final oldRequest = history.refresh();
      mid = 30;
      history.accountChanged();
      await history.refresh();
      stale.complete([_item(1, -1)]);
      await oldRequest;
      expect(history.progressFor('av:1'), isNull);
      expect(history.progressFor('av:2')?.fraction, 0.25);
      mid = null;
      expect(history.progressFor('av:2'), isNull);
      await history.refresh();
      expect(requested, [20, 30]);
    },
  );

  test(
    'mirrors the active player immediately and gives time for history sync',
    () async {
      final snapshot = Completer<List<HistoryItemModel>>();
      final history = DesktopWatchHistory(
        accountId: () => 20,
        fetch: (_, _, _) => snapshot.future,
      );
      addTearDown(history.dispose);
      final request = history.refresh();
      history.updateFromPlayback(
        mid: 20,
        key: 'av:1',
        cid: 50,
        progress: 45,
        duration: 90,
      );
      expect(history.progressFor('av:1', cid: 50)?.fraction, 0.5);
      expect(history.progressFor('av:1', cid: 99), isNull);
      snapshot.complete([_item(1, 30, cid: 50)]);
      await request;
      expect(history.progressFor('av:1', cid: 50)?.fraction, 0.5);
      history.updateFromPlayback(
        mid: 20,
        key: 'av:1',
        cid: 50,
        progress: -1,
        duration: 90,
      );
      expect(history.progressFor('av:1', cid: 50)?.finished, true);
    },
  );

  test(
    'only shows the matching part and invalidates reads after deletion',
    () async {
      var now = DateTime(2026);
      final pending = Completer<List<HistoryItemModel>>();
      final history = DesktopWatchHistory(
        accountId: () => 20,
        now: () => now,
        fetch: (_, _, _) async => now.minute == 0
            ? [_item(1, -1, cid: 22, part: 2), _item(5, -1, episode: 10)]
            : pending.future,
      );
      addTearDown(history.dispose);
      await history.refresh();
      expect(history.progressFor('av:1')?.finished, isNull);
      expect(history.progressFor('av:1', cid: 22)?.finished, true);
      expect(history.progressFor('ep:10')?.finished, true);
      now = now.add(const Duration(minutes: 3));
      final oldRead = history.refresh();
      history.historyDeleted(20, ids: 'archive_1');
      pending.complete([_item(1, -1, cid: 22, part: 2)]);
      await oldRead;
      expect(history.progressFor('av:1', cid: 22), isNull);
      expect(history.progressFor('ep:10')?.finished, true);
      history.historyDeleted(20);
      expect(history.progressFor('ep:10'), isNull);
    },
  );

  test(
    'the playlist keeps exact recent part progress across a part change',
    () async {
      final history = DesktopWatchHistory(
        accountId: () => 20,
        fetch: (_, _, _) async => [],
      );
      addTearDown(history.dispose);
      await history.refresh();
      history
        ..updateFromPlayback(
          mid: 20,
          key: 'av:1',
          cid: 51,
          progress: 30,
          duration: 100,
        )
        ..updateFromPlayback(
          mid: 20,
          key: 'av:1',
          cid: 52,
          progress: -1,
          duration: 200,
        );
      expect(history.progressFor('av:1', cid: 51), isNull);
      expect(
        history.progressFor('av:1', cid: 51, keepRecentParts: true)?.fraction,
        0.3,
      );
      expect(
        history.progressFor('av:1', cid: 52, keepRecentParts: true)?.finished,
        isTrue,
      );
      history.historyDeleted(20, ids: 'archive_1');
      expect(
        history.progressFor('av:1', cid: 51, keepRecentParts: true),
        isNull,
      );
    },
  );
}
