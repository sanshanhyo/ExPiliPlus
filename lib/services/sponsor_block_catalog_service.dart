import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter/foundation.dart';

/// The versioned, read-only server directory maintained with the application.
final class SponsorBlockCatalog {
  const SponsorBlockCatalog._({
    required this.servers,
    required this.timeout,
    required this.unhealthy,
    required this.checkedAt,
  });

  static const maxServers = 32;
  static const maxBytes = 64 * 1024;
  static const healthLifetime = Duration(days: 7);

  final List<String> servers;
  final Duration timeout;
  final Set<String> unhealthy;
  final DateTime? checkedAt;

  /// Stale health reports must not permanently remove a working default.
  Set<String> unhealthyAt(DateTime now) {
    final checked = checkedAt;
    return checked != null &&
            !checked.isAfter(now.add(const Duration(minutes: 5))) &&
            now.difference(checked) <= healthLifetime
        ? unhealthy
        : const {};
  }

  SponsorBlockCatalog currentAt(DateTime now) => SponsorBlockCatalog._(
    servers: servers,
    timeout: timeout,
    unhealthy: unhealthyAt(now),
    checkedAt: checkedAt,
  );

  static SponsorBlockCatalog? parse(Object? source) {
    try {
      if (source is String) {
        if (utf8.encode(source).length > maxBytes) return null;
        source = jsonDecode(source);
      }
      if (source is! Map ||
          source['version'] is! int ||
          source['version'] != 1) {
        return null;
      }
      final timeout = source['timeout'];
      final rawServers = source['servers'];
      final rawUnhealthy = source['unhealthy'] ?? const [];
      if (timeout is! int ||
          timeout < 500 ||
          timeout > 10000 ||
          rawServers is! List ||
          rawServers.isEmpty ||
          rawServers.length > maxServers ||
          rawUnhealthy is! List ||
          rawUnhealthy.length > maxServers) {
        return null;
      }
      final servers = <String>{};
      for (final value in rawServers) {
        final server = _server(value);
        if (server == null) return null;
        servers.add(server);
      }
      final unhealthy = <String>{};
      for (final value in rawUnhealthy) {
        final server = _server(value);
        if (server == null || !servers.contains(server)) return null;
        unhealthy.add(server);
      }
      final rawCheckedAt = source['checkedAt'];
      DateTime? checkedAt;
      if (rawCheckedAt != null) {
        if (rawCheckedAt is! String ||
            !RegExp(r'(?:Z|[+-]\d{2}:?\d{2})$').hasMatch(rawCheckedAt)) {
          return null;
        }
        checkedAt = DateTime.tryParse(rawCheckedAt)?.toUtc();
        if (checkedAt == null) return null;
      }
      return SponsorBlockCatalog._(
        servers: List.unmodifiable(servers),
        timeout: Duration(milliseconds: timeout),
        unhealthy: Set.unmodifiable(unhealthy),
        checkedAt: checkedAt,
      );
    } on FormatException {
      return null;
    }
  }

  static String? _server(Object? value) {
    if (value is! String || value.length > 2048) return null;
    final trimmed = value.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        trimmed.contains(RegExp(r'\s'))) {
      return null;
    }
    return uri.toString().replaceFirst(RegExp(r'/+$'), '');
  }

  Map<String, Object?> toJson() => {
    'version': 1,
    'timeout': timeout.inMilliseconds,
    'servers': servers,
    'unhealthy': unhealthy.toList(),
    if (checkedAt != null) 'checkedAt': checkedAt!.toIso8601String(),
  };
}

typedef SponsorBlockCatalogFetch = Future<Object?> Function(CancelToken token);
typedef SponsorBlockCatalogWrite = Future<void> Function(
  Map<String, Object?> value,
);

/// A failed update retains the last valid directory and never delays startup.
final class SponsorBlockCatalogService {
  SponsorBlockCatalogService({
    SponsorBlockCatalogFetch? fetch,
    Object? Function()? readCache,
    SponsorBlockCatalogWrite? writeCache,
    DateTime Function()? now,
  }) : _fetch = fetch ?? _download,
       _readCache = readCache ?? _readStored,
       _writeCache = writeCache ?? _writeStored,
       _now = now ?? DateTime.now;

  static SponsorBlockCatalogService instance = SponsorBlockCatalogService();
  static const directoryUrl =
      'https://raw.githubusercontent.com/sanshanhyo/ExPiliPlus/main/config/sponsorblock.json';
  static const cacheKey = 'sponsorBlockCatalog';
  static const refreshInterval = Duration(days: 1);
  static const failureBackoff = Duration(hours: 1);
  static const downloadTimeout = Duration(seconds: 6);

  final SponsorBlockCatalogFetch _fetch;
  final Object? Function() _readCache;
  final SponsorBlockCatalogWrite _writeCache;
  final DateTime Function() _now;
  final changes = ValueNotifier<int>(0);

  SponsorBlockCatalog? _catalog;
  DateTime? _lastSuccess;
  DateTime? _lastAttempt;
  bool _loaded = false;
  bool _disposed = false;
  Future<bool>? _refreshing;
  CancelToken? _token;
  Timer? _refreshTimer;

  SponsorBlockCatalog? get catalog {
    _ensureLoaded();
    return _catalog?.currentAt(_now());
  }

  Duration get timeout => catalog?.timeout ?? const Duration(seconds: 3);

  void _ensureLoaded() {
    if (_loaded) return;
    Object? cached;
    try {
      cached = _readCache();
    } catch (_) {
      // Some test and recovery paths have not opened the cache box yet.
      return;
    }
    _loaded = true;
    if (cached is! Map) return;
    _catalog = SponsorBlockCatalog.parse(cached['catalog']);
    final now = _now();
    DateTime? timestamp(Object? value) {
      if (value is! int || value < 0) return null;
      final result = DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
      return result.isAfter(now.add(const Duration(minutes: 5)))
          ? null
          : result;
    }

    try {
      _lastSuccess = _catalog == null ? null : timestamp(cached['lastSuccess']);
      _lastAttempt = timestamp(cached['lastAttempt']);
    } catch (_) {
      _lastSuccess = null;
      _lastAttempt = null;
    }
  }

  /// Periodic checks also cover devices that keep the app open for several days.
  void start() {
    if (_disposed || _refreshTimer != null) return;
    unawaited(refreshIfDue());
    _refreshTimer = Timer.periodic(
      failureBackoff,
      (_) => unawaited(refreshIfDue()),
    );
  }

  Future<bool> refreshIfDue({bool force = false}) {
    if (_disposed) return Future.value(false);
    _ensureLoaded();
    final refreshing = _refreshing;
    if (refreshing != null) return refreshing;
    if (!force) {
      final now = _now();
      if (_within(now, _lastSuccess, refreshInterval) ||
          _within(now, _lastAttempt, failureBackoff)) {
        return Future.value(false);
      }
    }
    return _refreshing = _refresh().whenComplete(() => _refreshing = null);
  }

  static bool _within(DateTime now, DateTime? previous, Duration period) =>
      previous != null &&
      !previous.isAfter(now) &&
      now.difference(previous) < period;

  Future<bool> _refresh() async {
    _lastAttempt = _now();
    final token = _token = CancelToken();
    try {
      final raw = await _fetch(token).timeout(
        downloadTimeout,
        onTimeout: () {
          token.cancel('SponsorBlock directory update timed out');
          throw TimeoutException('SponsorBlock directory update timed out');
        },
      );
      if (_disposed || token.isCancelled) return false;
      final updated = SponsorBlockCatalog.parse(raw);
      if (updated == null) return false;
      _catalog = updated;
      _lastSuccess = _now();
      changes.value++;
      return true;
    } catch (_) {
      return false;
    } finally {
      _token = null;
      if (!_disposed) {
        try {
          await _writeCache({
            if (_catalog != null) 'catalog': _catalog!.toJson(),
            if (_lastSuccess != null)
              'lastSuccess': _lastSuccess!.millisecondsSinceEpoch,
            if (_lastAttempt != null)
              'lastAttempt': _lastAttempt!.millisecondsSinceEpoch,
          });
        } catch (_) {
          // An unavailable cache must not discard a valid in-memory directory.
        }
      }
    }
  }

  static Object? _readStored() => GStorage.localCache.get(cacheKey);

  static Future<void> _writeStored(Map<String, Object?> value) =>
      GStorage.localCache.put(cacheKey, value);

  static Future<Object?> _download(CancelToken token) async {
    // Use a dedicated client without account interceptors or shared cookies.
    final client =
        Dio(
            BaseOptions(
              connectTimeout: downloadTimeout,
              receiveTimeout: downloadTimeout,
              followRedirects: false,
              responseType: ResponseType.plain,
              headers: const {'accept': 'application/json'},
              validateStatus: (status) => status == 200,
            ),
          )
          ..httpClientAdapter = IOHttpClientAdapter(
            // Directory updates retain certificate validation even when a video
            // source requires the application's permissive certificate override.
            createHttpClient: () => HttpClient()..badCertificateCallback = null,
          );
    try {
      final response = await client.get<String>(
        directoryUrl,
        cancelToken: token,
        onReceiveProgress: (received, _) {
          if (received > SponsorBlockCatalog.maxBytes) {
            token.cancel('SponsorBlock directory is too large');
          }
        },
      );
      return response.data;
    } finally {
      client.close(force: true);
    }
  }

  void dispose() {
    _disposed = true;
    _refreshTimer?.cancel();
    _token?.cancel('SponsorBlock directory service disposed');
    changes.dispose();
  }
}
