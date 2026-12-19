import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/sponsor_block.dart';
import 'package:ex_piliplus/http/sponsor_block_servers.dart';
import 'package:ex_piliplus/services/sponsor_block_catalog_service.dart';
import 'package:ex_piliplus/utils/settings_backup.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

const _remote = 'https://new-mirror.example';
const _manual = 'http://local.example:8000';
const _next = 'https://next-mirror.example';
final _now = DateTime.utc(2026, 12, 12);

class _Box implements Box<dynamic> {
  final records = <dynamic, dynamic>{};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      records.containsKey(key) ? records[key] : defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async => records[key] = value;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);
  final FutureOr<ResponseBody> Function(RequestOptions) respond;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _empty() => ResponseBody.fromString(
  '[]',
  200,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final box = _Box();
  final original = SponsorBlockCatalogService.instance;
  late SponsorBlockCatalogService catalog;
  late Dio client;

  void directory({
    List<String> servers = const [...SponsorBlockServers.builtIn, _remote],
    List<String> unhealthy = const [],
    int timeout = 3000,
  }) {
    catalog.dispose();
    catalog = SponsorBlockCatalogService(
      readCache: () => {
        'catalog': {
          'version': 1,
          'timeout': timeout,
          'servers': servers,
          'unhealthy': unhealthy,
          'checkedAt': _now.toIso8601String(),
        },
        'lastSuccess': _now.millisecondsSinceEpoch,
      },
      writeCache: (_) async {},
      now: () => _now,
    );
    SponsorBlockCatalogService.instance = catalog;
  }

  setUpAll(() {
    GStorage.setting = box;
    Request();
    Request.dio.interceptors.clear();
  });
  setUp(() {
    box.records.clear();
    catalog = SponsorBlockCatalogService(readCache: () => null);
    directory();
    client = Dio();
  });
  tearDown(() {
    client.close(force: true);
    catalog.dispose();
    SponsorBlockCatalogService.instance = original;
  });

  test(
    'remote additions are queried but editing never grants uploads',
    () async {
      expect(Pref.blockServers, [...SponsorBlockServers.builtIn, _remote]);
      expect(Pref.blockWritableServers, SponsorBlockServers.builtIn);
      await Pref.saveBlockServers(
        [
          ...Pref.blockServers.where(
            (item) => item != SponsorBlockServers.primary,
          ),
          _manual,
        ],
        addedManually: [_manual],
      );
      expect(Pref.blockServers, containsAll([_remote, _manual]));
      expect(Pref.blockWritableServers, contains(_manual));
      expect(Pref.blockWritableServers, isNot(contains(_remote)));
      await Pref.saveBlockServers(Pref.blockServers);
      expect(Pref.blockWritableServers, isNot(contains(_remote)));
    },
  );

  test(
    'valid directory retires implicit defaults but never manual sources',
    () {
      directory(
        servers: [_remote, SponsorBlockServers.primary],
        unhealthy: [SponsorBlockServers.primary],
      );
      expect(Pref.blockServers, [_remote]);
      expect(Pref.blockWritableServers, isEmpty);
      box.records[SettingBoxKey.blockExtraServers] = [_manual];
      expect(Pref.blockServers, [_manual, _remote]);
      expect(Pref.blockWritableServers, [_manual]);
      box.records[SettingBoxKey.blockServers] = [
        _manual,
        SponsorBlockServers.primary,
      ];
      expect(Pref.blockServers, [
        _manual,
        SponsorBlockServers.primary,
        _remote,
      ]);
      // Invalid/unavailable catalog keeps the local fallback and explicit choices.
      directory(servers: []);
      expect(Pref.blockServers, [_manual, SponsorBlockServers.primary]);
      box.records.clear();
      expect(Pref.blockServers, SponsorBlockServers.builtIn);
    },
  );

  test('explicit upload consent survives refresh and can be revoked', () async {
    await Pref.setBlockServerWritable(_remote, true);
    expect(Pref.blockWritableServers, contains(_remote));
    directory(servers: [_remote, _next]);
    expect(Pref.blockServers, containsAll([_remote, _next]));
    expect(Pref.blockWritableServers, isNot(contains(_next)));
    await Pref.setBlockServerWritable(_remote, false);
    expect(Pref.blockWritableServers, isNot(contains(_remote)));
    expect(Pref.blockServers, contains(_remote));
  });

  test(
    'removed remote and built-in entries do not return with updates',
    () async {
      final removed = SponsorBlockServers.builtIn.first;
      await Pref.saveBlockServers([
        for (final item in Pref.blockServers)
          if (item != removed && item != _remote) item,
      ]);
      directory(servers: [removed, _remote, _next]);
      expect(Pref.blockServers, isNot(contains(removed)));
      expect(Pref.blockServers, isNot(contains(_remote)));
      expect(Pref.blockServers, contains(_next));
      expect(Pref.blockWritableServers, isNot(contains(_next)));
      await Pref.saveBlockServers(Pref.blockServers);
      expect(Pref.blockServers, isNot(contains(_remote)));
    },
  );

  test('saved empty list stays disabled until an explicit restore', () async {
    await Pref.saveBlockServers([]);
    directory(servers: [_remote, _next]);
    expect(Pref.blockServers, isEmpty);
    expect(Pref.blockWritableServers, isEmpty);
    await Pref.saveBlockServers([_manual], addedManually: [_manual]);
    expect(Pref.blockServers, [_manual]);
    await Pref.saveBlockServers(
      SponsorBlockServers.builtIn.toList(),
      restoreDefaults: true,
    );
    expect(Pref.blockServers, [...SponsorBlockServers.builtIn, _remote, _next]);
    expect(Pref.blockWritableServers, SponsorBlockServers.builtIn);
  });

  test(
    'legacy custom source and old deleted built-ins remain authoritative',
    () {
      box.records[SettingBoxKey.blockServer] = _manual;
      expect(Pref.blockServers, [_manual]);
      expect(Pref.blockWritableServers, [_manual]);
      box.records[SettingBoxKey.blockServers] = [SponsorBlockServers.primary];
      directory(servers: [...SponsorBlockServers.builtIn, _remote]);
      expect(Pref.blockServers, [SponsorBlockServers.primary, _remote]);
      expect(Pref.blockWritableServers, [SponsorBlockServers.primary]);
    },
  );

  test(
    'unhealthy report cannot remove manual entries or grant permissions',
    () async {
      await Pref.saveBlockServers(
        [...Pref.blockServers, _manual],
        addedManually: [_manual],
      );
      directory(servers: [_remote, _next], unhealthy: [_remote, _next]);
      expect(Pref.blockServers, contains(_remote));
      expect(Pref.blockServers, contains(_manual));
      expect(Pref.blockServers, isNot(contains(_next)));
      expect(Pref.blockWritableServers, isNot(contains(_remote)));
    },
  );

  test(
    'backups preserve read-only permissions, deletions and disabled state',
    () async {
      await Pref.saveBlockServers(
        [
          ...Pref.blockServers.where(
            (item) => item != SponsorBlockServers.primary,
          ),
          _manual,
        ],
        addedManually: [_manual],
      );
      final expected = Pref.blockServers;
      final writable = Pref.blockWritableServers;
      for (final imported in [
        SettingsBackup.prepareForImport(
          SettingsBackup.prepareForExport(box.records),
        ),
        SettingsBackup.prepareForImport(
          const {},
          exPiliPlus: SettingsBackup.prepareExPiliPlusForExport(
            box.records,
            const {},
          ),
        ),
      ]) {
        box.records
          ..clear()
          ..addAll(imported);
        expect(Pref.blockServers, expected);
        expect(Pref.blockWritableServers, writable);
        expect(Pref.blockWritableServers, isNot(contains(_remote)));
      }
      await Pref.saveBlockServers([]);
      final imported = SettingsBackup.prepareForImport(
        SettingsBackup.prepareForExport(box.records),
      );
      box.records
        ..clear()
        ..addAll(imported);
      directory(servers: [_remote, _next]);
      expect(Pref.blockServers, isEmpty);
      expect(Pref.blockWritableServers, isEmpty);
    },
  );

  test(
    'read-only sources receive lookups but no identifiers or mutations',
    () async {
      final adapter = _Adapter((_) => _empty());
      client.httpClientAdapter = adapter;
      Request.dio.httpClientAdapter = adapter;
      await SponsorBlock.getSkipSegments(
        bvid: 'BVtest',
        cid: 123,
        client: client,
      );
      expect(
        adapter.requests.map((item) => item.uri.origin),
        contains(_remote),
      );
      expect(
        adapter.requests.every(
          (item) => !item.queryParameters.containsKey('userID'),
        ),
        isTrue,
      );
      adapter.requests.clear();
      await SponsorBlock.postSkipSegments(
        bvid: 'BVtest',
        cid: 123,
        videoDuration: 100,
        segments: [],
        client: client,
      );
      expect(adapter.requests, hasLength(1));
      expect(adapter.requests.single.uri.origin, isNot(_remote));
      expect(
        await SponsorBlock.voteOnSponsorTime(
          uuid: 'segment',
          type: 1,
          server: _remote,
        ),
        isA<Error>(),
      );
      expect(
        await SponsorBlock.viewedVideoSponsorTime('segment', server: _remote),
        isA<Error>(),
      );
      adapter.requests.clear();
      box.records[SettingBoxKey.blockServerWritable] = <String>[];
      expect(await SponsorBlock.userInfo(const []), isA<Error>());
      expect(
        await SponsorBlock.postPortVideo(
          bvid: 'BVtest',
          cid: 123,
          ytbId: 'video',
          videoDuration: 100,
        ),
        isA<Error>(),
      );
      expect(
        await SponsorBlock.postSkipSegments(
          bvid: 'BVtest',
          cid: 123,
          videoDuration: 100,
          segments: [],
          client: client,
          server: _remote,
        ),
        isA<Error>(),
      );
      expect(adapter.requests, isEmpty);
    },
  );

  test(
    'measurement uses validated remote timeout and stays anonymous',
    () async {
      directory(timeout: 700);
      final adapter = _Adapter((options) {
        expect(options.connectTimeout, const Duration(milliseconds: 700));
        expect(options.sendTimeout, const Duration(milliseconds: 700));
        expect(options.receiveTimeout, const Duration(milliseconds: 700));
        expect(options.queryParameters, isEmpty);
        return ResponseBody.fromString('100', 200);
      });
      client.httpClientAdapter = adapter;
      expect(
        await SponsorBlock.measureServer(_remote, client: client),
        isNotNull,
      );
    },
  );
}
