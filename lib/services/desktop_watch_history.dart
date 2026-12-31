import 'dart:async' show unawaited;

import 'package:yuri/http/user.dart';
import 'package:yuri/models_new/history/list.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/id_utils.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:flutter/foundation.dart';

String? desktopWatchHistoryKey({int? aid, String? bvid, int? episodeId}) {
  if (episodeId != null && episodeId > 0) return 'ep:$episodeId';
  if (aid != null && aid > 0) return 'av:$aid';
  if (bvid == null ||
      !IdUtils.bvRegexExact.hasMatch(bvid) ||
      !bvid.codeUnits.skip(3).every(IdUtils.invData.containsKey)) {
    return null;
  }
  return 'av:${IdUtils.bv2av(bvid)}';
}

typedef DesktopHistoryFetcher = Future<List<HistoryItemModel>?> Function(
  int mid,
  int? max,
  int? viewAt,
);

typedef DesktopCoverProgress = ({double fraction, bool finished});

class _WatchEntry {
  const _WatchEntry({
    required this.progress,
    required this.duration,
    this.cid,
    this.part,
    this.historyId,
    this.video,
  });

  final int progress;
  final int duration;
  final int? cid;
  final int? part;
  final String? historyId;
  final HistoryItemModel? video;
}

/// A shared, bounded view of the signed-in history account's recent playback.
/// Desktop cover marks and explicitly mounted mobile shelves share this index.
class DesktopWatchHistory extends ChangeNotifier {
  DesktopWatchHistory({
    required this._fetch,
    required this._accountId,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  static final instance = DesktopWatchHistory(
    accountId: _historyAccountId,
    fetch: _fetchRecentPage,
  );

  static const _pageSize = 30;
  static const _pageLimit = 3;
  static const _refreshInterval = Duration(minutes: 2);
  static const _localGrace = Duration(seconds: 30);
  static const _localLimit = 90;

  final DesktopHistoryFetcher _fetch;
  final int? Function() _accountId;
  final DateTime Function() _now;
  Map<String, _WatchEntry> _entries = {};
  final Map<String, ({_WatchEntry entry, DateTime at})> _local = {};
  final Map<(String, int), _WatchEntry> _recentParts = {};
  int? _mid;
  int _revision = 0;
  DateTime? _lastAttempt;
  Future<void>? _pending;
  bool _active = false;
  bool _disposed = false;

  int _mobileReaders = 0;
  bool get mobileListening => _mobileReaders > 0;

  /// A normal mobile home never requests history. Multiple copies of the
  /// same shelf share one fetch, and the last unmount invalidates pending work.
  void retainMobileShelf() {
    if (_disposed || ++_mobileReaders != 1) return;
    Accounts.libraryRevision.addListener(_mobileAccountChanged);
    unawaited(refresh());
  }

  void _mobileAccountChanged() {
    if (_disposed || !mobileListening) return;
    _clearMobileCache();
    notifyListeners();
    unawaited(refresh());
  }

  void _clearMobileCache() {
    _revision++;
    _pending = null;
    _lastAttempt = null;
    _mid = null;
    _active = false;
    _entries.clear();
    _local.clear();
    _recentParts.clear();
  }

  void releaseMobileShelf() {
    if (!mobileListening || --_mobileReaders != 0) return;
    Accounts.libraryRevision.removeListener(_mobileAccountChanged);
    _clearMobileCache();
  }

  static int? _historyAccountId() {
    // Deliberately do not fall back to the main account for an incognito
    // heartbeat. The user can still open History manually.
    if (PlatformUtils.isMobile && !Accounts.heartbeat.isLogin) return null;
    final account = Accounts.history;
    return account.isLogin ? account.mid : null;
  }

  static Future<List<HistoryItemModel>?> _fetchRecentPage(
    int mid,
    int? max,
    int? viewAt,
  ) async {
    final account = Accounts.history;
    if (!account.isLogin || account.mid != mid) return null;
    final response = await UserHttp.historyList(
      type: 'all',
      account: account,
      ps: _pageSize,
      max: max,
      viewAt: viewAt,
    );
    final history = response.dataOrNull;
    return history == null ? null : history.list ?? const [];
  }

  bool _syncAccount() {
    final mid = _accountId();
    if (mid == _mid) return false;
    _mid = mid;
    _revision++;
    _pending = null;
    _lastAttempt = null;
    _entries.clear();
    _local.clear();
    _recentParts.clear();
    notifyListeners();
    return true;
  }

  void accountChanged() {
    if (_active && !_disposed && _syncAccount()) {
      unawaited(refresh());
    }
  }

  /// Refreshes opportunistically when entering the app or returning from a
  /// page. Requests are shared across both feeds and throttled per account.
  Future<void> refresh() {
    if (_disposed) return Future.value();
    _active = true;
    _syncAccount();
    final mid = _mid;
    if (mid == null) return Future.value();
    if (_pending case final pending?) return pending;
    final now = _now();
    final lastAttempt = _lastAttempt;
    if (lastAttempt != null && now.difference(lastAttempt) < _refreshInterval) {
      return Future.value();
    }
    _lastAttempt = now;
    final revision = _revision;
    return _pending = _refresh(mid, revision, now).whenComplete(() {
      if (revision == _revision) _pending = null;
    });
  }

  bool _isCurrent(int mid, int revision) =>
      !_disposed && _accountId() == mid && revision == _revision;

  Future<void> _refresh(int mid, int revision, DateTime started) async {
    final recent = <String, _WatchEntry>{};
    int? max;
    int? viewAt;
    try {
      for (var page = 0; page < _pageLimit; page++) {
        final items = await _fetch(mid, max, viewAt);
        if (!_isCurrent(mid, revision)) return;
        if (items == null) {
          // An unavailable history endpoint should leave the current marks
          // visible until we can refresh it again.
          return;
        }
        for (final item in items) {
          final history = item.history;
          final key = switch (history.business) {
            'archive' => desktopWatchHistoryKey(
              aid: history.oid,
              bvid: history.bvid,
            ),
            'pgc' when (history.epid ?? 0) > 0 => desktopWatchHistoryKey(
              episodeId: history.epid,
            ),
            _ => null,
          };
          final progress = item.progress;
          if (key == null || progress == null || progress < -1) continue;
          recent.putIfAbsent(
            key,
            () => _WatchEntry(
              progress: progress,
              duration: item.duration ?? 0,
              cid: history.cid,
              part: history.page,
              video: item,
              historyId: '${history.business}_${item.kid ?? history.oid}',
            ),
          );
        }
        final last = items.lastOrNull;
        if (last == null || items.length < _pageSize) break;
        final next = last.history.oid;
        final nextViewAt = last.viewAt;
        if (next == null ||
            nextViewAt == null ||
            (next == max && nextViewAt == viewAt)) {
          break;
        }
        max = next;
        viewAt = nextViewAt;
      }
    } catch (_) {
      return;
    }

    // The history response can lag behind an already-recorded player event.
    _local.removeWhere(
      (_, value) => started.difference(value.at) >= _localGrace,
    );
    _entries = recent;
    notifyListeners();
  }

  /// Mirrors a playback event that the player's existing history reporting
  /// path has accepted. No new playback report is sent here.
  void updateFromPlayback({
    required int mid,
    required String key,
    required int? cid,
    required int progress,
    required int duration,
  }) {
    if (_disposed || mid <= 0 || mid != _accountId() || progress < -1) return;
    _syncAccount();
    final partKey = cid == null || cid <= 0 ? null : (key, cid);
    // The next route return needs a title and thumbnail for a new video.
    // Never fetch on the playback heartbeat itself.
    if (mobileListening &&
        (!_entries.containsKey(key) || _entries[key]?.cid != cid)) {
      _lastAttempt = null;
    }
    final previous = _local[key]?.entry ?? _entries[key];
    final previousPart = partKey == null ? previous : _recentParts[partKey];
    final samePart = previousPart ?? (previous?.cid == cid ? previous : null);
    final entry = _WatchEntry(
      progress: progress,
      duration: duration > 0 ? duration : (samePart?.duration ?? 0),
      cid: cid,
      part: samePart?.part,
      historyId: samePart?.historyId ?? previous?.historyId,
    );
    _local.remove(key);
    if (_local.length >= _localLimit) _local.remove(_local.keys.first);
    _local[key] = (entry: entry, at: _now());
    if (partKey != null) {
      _recentParts.remove(partKey);
      if (_recentParts.length >= _localLimit) {
        _recentParts.remove(_recentParts.keys.first);
      }
      _recentParts[partKey] = entry;
    }
    notifyListeners();
  }

  /// Invalidate an in-flight history read when the user deletes records.
  void historyDeleted(int mid, {String? ids}) {
    if (_disposed || mid != _mid) return;
    _revision++;
    _pending = null;
    if (ids == null) {
      _entries.clear();
      _local.clear();
      _recentParts.clear();
    } else {
      final removed = ids.split(',').toSet();
      bool wasDeleted(String key, _WatchEntry entry) {
        final byId = removed.contains(entry.historyId);
        final byArchive =
            key.startsWith('av:') &&
            removed.contains('archive_${key.substring(3)}');
        return byId || byArchive;
      }

      _entries.removeWhere(wasDeleted);
      _local.removeWhere((key, value) => wasDeleted(key, value.entry));
      _recentParts.removeWhere((key, entry) => wasDeleted(key.$1, entry));
    }
    notifyListeners();
  }

  /// Uses the same account, deletion events and page cache as the cover marks.
  /// A local update may belong to another part, so only resume a matching CID.
  Iterable<HistoryItemModel> get resumableVideos sync* {
    if (_mid == null || _mid != _accountId()) return;
    for (final row in _entries.entries) {
      final item = row.value.video;
      if (item == null ||
          item.history.oid == null ||
          item.title?.trim().isNotEmpty != true) {
        continue;
      }
      final current = _local[row.key]?.entry ?? row.value;
      if (current.cid != row.value.cid ||
          current.progress <= 0 ||
          (current.duration > 0 && current.progress >= current.duration)) {
        continue;
      }
      yield HistoryItemModel(
        history: item.history,
        title: item.title,
        cover: item.cover,
        progress: current.progress,
        duration: current.duration,
      );
    }
  }

  DesktopCoverProgress? progressFor(
    String key, {
    int? cid,
    int duration = 0,
    bool keepRecentParts = false,
  }) {
    if (_mid == null || _mid != _accountId()) return null;
    final preferred = _local[key]?.entry ?? _entries[key];
    final entry = keepRecentParts && cid != null && preferred?.cid != cid
        ? _recentParts[(key, cid)] ?? preferred
        : preferred;
    if (entry == null || entry.progress == 0) return null;
    final requestedPart = cid != null && cid > 0;
    if (requestedPart
        ? entry.cid != null && entry.cid != cid
        : (entry.part ?? 1) > 1) {
      return null;
    }
    if (entry.progress == -1) return (fraction: 1, finished: true);
    final total = entry.duration > 0 ? entry.duration : duration;
    if (total <= 0) return null;
    return (
      fraction: (entry.progress / total).clamp(0.0, 1.0),
      finished: false,
    );
  }

  @override
  void dispose() {
    if (mobileListening) {
      Accounts.libraryRevision.removeListener(_mobileAccountChanged);
      _mobileReaders = 0;
    }
    _disposed = true;
    super.dispose();
  }
}
