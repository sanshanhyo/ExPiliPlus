import 'dart:async';
import 'dart:convert';

import 'package:yuri/http/sponsor_block_catalog.dart';
import 'package:yuri/http/sponsor_block_servers.dart';

/// A synchronous read plan with a detached, coalesced directory refresh.
/// No lookup, account operation or app startup waits for GitHub.
class SponsorBlockDirectory {
  SponsorBlockDirectory({
    required this.read,
    required this.write,
    required this.enabled,
    this.fetch = _fetch,
    this.now = DateTime.now,
  });

  static const catalogKey = 'sb.directory.v1';
  static const fetchedKey = 'sb.directory.time';
  static const winnerKey = 'sb.directory.winner';
  static const _period = Duration(hours: 6);
  final Object? Function(String) read;
  final Future<void> Function(String, Object) write;
  final bool Function() enabled;
  final Future<String> Function() fetch;
  final DateTime Function() now;
  DateTime? _retryAt;
  Future<void>? _refreshing;
  var _offset = 0;

  static Future<String> _fetch() =>
      SponsorBlockCatalog.read(SponsorBlockCatalog.published, 16384);

  List<String> current() {
    try {
      return SponsorBlockCatalog.parse(read(catalogKey), now());
    } on FormatException {
      return SponsorBlockServers.builtIn;
    }
  }

  Future<void> refresh() {
    if (!enabled()) return Future.value();
    final active = _refreshing;
    if (active != null) return active;
    final time = now();
    if (_retryAt != null && time.isBefore(_retryAt!)) return Future.value();
    final saved = read(fetchedKey);
    final age = saved is int ? time.millisecondsSinceEpoch - saved : -1;
    if (age >= 0 && age < _period.inMilliseconds) return Future.value();
    return _refreshing = _load().whenComplete(() => _refreshing = null);
  }

  Future<void> _load() async {
    try {
      final data = jsonDecode(await fetch()) as Map<String, dynamic>;
      final time = now();
      SponsorBlockCatalog.parse(data, time);
      if (!enabled()) return;
      await write(catalogKey, data);
      await write(fetchedKey, time.millisecondsSinceEpoch);
      _retryAt = null;
    } catch (_) {
      _retryAt = now().add(const Duration(minutes: 30));
    }
  }

  /// Keep at most four public requests for a lookup, irrespective of catalog
  /// size. Rotate the reserve slot rather than disclosing one BV to every peer.
  List<String> candidates() {
    if (!enabled()) return const [];
    unawaited(refresh());
    final pool = current();
    final preferred = read(winnerKey);
    final options = <String>{
      if (preferred is String && pool.contains(preferred)) preferred,
      ...pool.where(SponsorBlockCatalog.primaries.contains),
    };
    final others = pool.where((s) => !options.contains(s)).toList();
    final start = _offset++;
    return {
      ...options,
      for (var i = 0; i < others.length; i++)
        others[(start + i) % others.length],
      ...SponsorBlockCatalog.primaries,
    }.take(4).toList();
  }

  Future<void> remember(String server) async {
    try {
      if (enabled() &&
          current().contains(server) &&
          read(winnerKey) != server) {
        await write(winnerKey, server);
      }
    } catch (_) {
      // Closing or resetting the cache must never affect playback.
    }
  }
}
