import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/services/sponsor_block_catalog_service.dart';
import 'package:flutter_test/flutter_test.dart';

const _first = 'https://first.example';
const _second = 'https://second.example/api';

Map<String, Object?> _directory({
  List<String> servers = const [_first, _second],
  int timeout = 3000,
  List<String> unhealthy = const [],
  DateTime? checkedAt,
}) => {
  'version': 1,
  'timeout': timeout,
  'servers': servers,
  'unhealthy': unhealthy,
  if (checkedAt != null) 'checkedAt': checkedAt.toIso8601String(),
};

void main() {
  test(
    'repository directory is accepted by the production update path',
    () async {
      final raw = File('config/sponsorblock.json').readAsStringSync();
      Object? cached;
      final service = SponsorBlockCatalogService(
        readCache: () => null,
        writeCache: (value) async => cached = value,
        fetch: (_) async => raw,
      );
      addTearDown(service.dispose);
      expect(await service.refreshIfDue(), isTrue);
      expect(service.catalog?.servers, isNotEmpty);
      expect(
        (cached as Map)['catalog'],
        SponsorBlockCatalog.parse(raw)!.toJson(),
      );
    },
  );

  group('directory validation', () {
    test('normalizes HTTPS URLs and preserves their first occurrence', () {
      final catalog = SponsorBlockCatalog.parse(
        jsonEncode(
          _directory(
            servers: [
              ' https://FIRST.example:443/ ',
              _second,
              '$_first/',
            ],
            timeout: 500,
          ),
        ),
      );
      expect(catalog?.servers, [_first, _second]);
      expect(catalog?.timeout, const Duration(milliseconds: 500));
    });

    test('rejects malformed, unsupported and oversized directories', () {
      final valid = _directory();
      for (final bad in <Object?>[
        null,
        [],
        '{',
        {...valid, 'version': 2},
        {...valid, 'version': 1.0},
        {...valid, 'timeout': '3000'},
        {...valid, 'timeout': 499},
        {...valid, 'timeout': 10001},
        {...valid, 'servers': []},
        {...valid, 'servers': List.filled(33, _first)},
        {
          ...valid,
          'servers': ['http://first.example'],
        },
        {
          ...valid,
          'servers': ['https://user:secret@first.example'],
        },
        {
          ...valid,
          'servers': ['$_first?token=secret'],
        },
        {
          ...valid,
          'servers': ['$_first#fragment'],
        },
        {
          ...valid,
          'servers': ['https://first.example/a b'],
        },
        {
          ...valid,
          'servers': [1],
        },
        {
          ...valid,
          'unhealthy': ['https://unknown.example'],
        },
        {...valid, 'checkedAt': '2026-12-12T12:00:00'},
        jsonEncode({...valid, 'padding': 'x' * SponsorBlockCatalog.maxBytes}),
      ]) {
        expect(SponsorBlockCatalog.parse(bad), isNull, reason: '$bad');
      }
    });

    test('uses health failures only while their observation is fresh', () {
      final now = DateTime.utc(2026, 12, 12);
      final catalog = SponsorBlockCatalog.parse(
        _directory(unhealthy: [_first], checkedAt: now),
      )!;
      expect(catalog.currentAt(now).unhealthy, {_first});
      expect(
        catalog.currentAt(now.add(const Duration(days: 8))).unhealthy,
        isEmpty,
      );
      expect(
        catalog.currentAt(now.subtract(const Duration(hours: 1))).unhealthy,
        isEmpty,
      );
      expect(
        SponsorBlockCatalog.parse(
          _directory(unhealthy: [_first]),
        )!.currentAt(now).unhealthy,
        isEmpty,
      );
      expect(SponsorBlockCatalog.parse(catalog.toJson())?.servers, [
        _first,
        _second,
      ]);
    });
  });

  test(
    'uses valid disk cache immediately and refreshes after one day',
    () async {
      var now = DateTime.utc(2026, 12, 12);
      Object? cache = {
        'catalog': _directory(),
        'lastSuccess': now.millisecondsSinceEpoch,
        'lastAttempt': now.millisecondsSinceEpoch,
      };
      var calls = 0;
      final service = SponsorBlockCatalogService(
        readCache: () => cache,
        writeCache: (value) async => cache = value,
        now: () => now,
        fetch: (_) async {
          calls++;
          return _directory(servers: [_second], timeout: 4500);
        },
      );
      addTearDown(service.dispose);
      expect(service.catalog?.servers, [_first, _second]);
      expect(await service.refreshIfDue(), isFalse);
      expect(calls, 0);
      now = now.add(const Duration(days: 1));
      expect(await service.refreshIfDue(), isTrue);
      expect(calls, 1);
      expect(service.catalog?.servers, [_second]);
      expect(service.timeout, const Duration(milliseconds: 4500));
      expect((cache as Map)['lastSuccess'], now.millisecondsSinceEpoch);
    },
  );

  test(
    'coalesces overlapping updates and notifies once for a valid response',
    () async {
      final response = Completer<Object?>();
      var calls = 0;
      final service = SponsorBlockCatalogService(
        readCache: () => null,
        writeCache: (_) async {},
        fetch: (_) {
          calls++;
          return response.future;
        },
      );
      addTearDown(service.dispose);
      var notifications = 0;
      service.changes.addListener(() => notifications++);
      final first = service.refreshIfDue();
      final next = service.refreshIfDue(force: true);
      expect(identical(first, next), isTrue);
      expect(calls, 1);
      response.complete(_directory());
      expect(await first, isTrue);
      expect(await next, isTrue);
      expect(notifications, 1);
    },
  );

  test(
    'invalid response retains the last good cache with a one hour backoff',
    () async {
      var now = DateTime.utc(2026, 12, 12);
      Object? cache = {
        'catalog': _directory(),
        'lastSuccess': now
            .subtract(const Duration(days: 2))
            .millisecondsSinceEpoch,
      };
      var calls = 0;
      final service = SponsorBlockCatalogService(
        readCache: () => cache,
        writeCache: (value) async => cache = value,
        now: () => now,
        fetch: (_) async {
          calls++;
          return {'version': 99};
        },
      );
      addTearDown(service.dispose);
      expect(await service.refreshIfDue(), isFalse);
      expect(service.catalog?.servers, [_first, _second]);
      expect(await service.refreshIfDue(), isFalse);
      expect(calls, 1);
      now = now.add(const Duration(hours: 1));
      expect(await service.refreshIfDue(), isFalse);
      expect(calls, 2);
      expect((cache as Map)['catalog'], _directory());
    },
  );

  test('network failure backoff survives restarting the service', () async {
    final now = DateTime.utc(2026, 12, 12);
    Object? cache;
    var calls = 0;
    SponsorBlockCatalogService create() => SponsorBlockCatalogService(
      readCache: () => cache,
      writeCache: (value) async => cache = value,
      now: () => now,
      fetch: (_) {
        calls++;
        return Future.error(
          DioException(requestOptions: RequestOptions(path: '/directory')),
        );
      },
    );
    final first = create();
    expect(await first.refreshIfDue(), isFalse);
    first.dispose();
    final restarted = create();
    addTearDown(restarted.dispose);
    expect(await restarted.refreshIfDue(), isFalse);
    expect(calls, 1);
    expect(restarted.catalog, isNull);
    expect(restarted.timeout, const Duration(seconds: 3));
  });

  test(
    'corrupt cache and unavailable storage do not prevent a valid update',
    () async {
      var storageOpen = false;
      final service = SponsorBlockCatalogService(
        readCache: () {
          if (!storageOpen) throw StateError('not initialized');
          return {
            'catalog': _directory(),
            'lastSuccess': 9223372036854775807,
          };
        },
        writeCache: (_) async => throw StateError('not writable'),
        fetch: (_) async => _directory(servers: [_second]),
      );
      addTearDown(service.dispose);
      expect(service.catalog, isNull);
      storageOpen = true;
      expect(await service.refreshIfDue(), isTrue);
      expect(service.catalog?.servers, [_second]);
    },
  );

  testWidgets(
    'background update has a total deadline and cancels its request',
    (tester) async {
      final response = Completer<Object?>();
      late CancelToken token;
      final service = SponsorBlockCatalogService(
        readCache: () => null,
        writeCache: (_) async {},
        fetch: (value) {
          token = value;
          return response.future;
        },
      );
      addTearDown(service.dispose);
      final pending = service.refreshIfDue();
      await tester.pump(SponsorBlockCatalogService.downloadTimeout);
      expect(await pending, isFalse);
      expect(token.isCancelled, isTrue);
      response.complete(_directory());
      await tester.pump();
      expect(service.catalog, isNull);
    },
  );

  testWidgets(
    'start checks daily while running and dispose stops all future work',
    (tester) async {
      var calls = 0;
      final service =
          SponsorBlockCatalogService(
              readCache: () => null,
              writeCache: (_) async {},
              now: () => tester.binding.clock.now(),
              fetch: (_) async {
                calls++;
                return _directory();
              },
            )
            ..start()
            ..start();
      await tester.pump();
      expect(calls, 1);
      await tester.pump(const Duration(hours: 23));
      expect(calls, 1);
      await tester.pump(const Duration(hours: 1));
      expect(calls, 2);
      service.dispose();
      await tester.pump(const Duration(days: 2));
      expect(calls, 2);
      expect(await service.refreshIfDue(force: true), isFalse);
    },
  );

  test(
    'dispose cancels a pending update without publishing a late response',
    () async {
      final response = Completer<Object?>();
      late CancelToken token;
      var writes = 0;
      final service = SponsorBlockCatalogService(
        readCache: () => null,
        writeCache: (_) async => writes++,
        fetch: (value) {
          token = value;
          return response.future;
        },
      );
      final pending = service.refreshIfDue();
      service.dispose();
      expect(token.isCancelled, isTrue);
      response.complete(_directory());
      expect(await pending, isFalse);
      expect(service.catalog, isNull);
      expect(writes, 0);
    },
  );
}
