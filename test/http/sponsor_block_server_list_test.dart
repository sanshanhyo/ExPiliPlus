import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/sponsor_block.dart';
import 'package:ex_piliplus/http/sponsor_block_servers.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/settings_backup.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

const _private = 'https://private.example';
const _other = 'https://other.example';

class _SettingsBox implements Box<dynamic> {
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
  final cancelled = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    unawaited(cancelFuture?.then((_) => cancelled.add(options)));
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _plain(String value, [int status = 200]) =>
    ResponseBody.fromString(value, status);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final box = _SettingsBox();
  late Dio client;

  setUpAll(() {
    GStorage.setting = box;
    Request();
    Request.dio.interceptors.clear();
  });
  setUp(() {
    box.records.clear();
    client = Dio();
  });
  tearDown(() => client.close(force: true));

  test(
    'fresh settings use four defaults, preserving legacy custom selection',
    () {
      expect(Pref.blockServers, SponsorBlockServers.builtIn);
      box.records[SettingBoxKey.blockServer] = _private;
      expect(Pref.blockServers, [_private]);
      box.records[SettingBoxKey.blockExtraServers] = [
        ' $_other/ ',
        _private,
        'https://name:password@invalid.example',
      ];
      expect(Pref.blockServers, [_private, _other]);
      expect(box.records.containsKey(SettingBoxKey.blockServers), isFalse);
    },
  );

  test(
    'saved list controls order and never restores deleted defaults',
    () async {
      await box.put(SettingBoxKey.blockServers, [
        ' $_other/ ',
        SponsorBlockServers.primary,
        _other,
        null,
        3,
        'file:///invalid',
      ]);
      expect(Pref.blockServers, [_other, SponsorBlockServers.primary]);
      expect(Pref.blockServer, _other);
      box.records[SettingBoxKey.blockServer] = _private;
      box.records[SettingBoxKey.blockExtraServers] = [_private];
      expect(Pref.blockServers, [_other, SponsorBlockServers.primary]);
      await box.put(SettingBoxKey.blockServers, []);
      expect(Pref.blockServers, isEmpty);
      expect(Pref.blockServer, isEmpty);
    },
  );

  test('normalization deduplicates host case and default ports but preserves API paths', () {
    expect(
      SponsorBlockServers.normalizeList([
        'HTTPS://BSB.PRTS.CC/',
        'https://bsb.prts.cc:443/',
        'http://EXAMPLE.com:80/Case/',
        'http://example.com/Case',
        'https://example.com:444/Case/',
      ]),
      [
        SponsorBlockServers.primary,
        'http://example.com/Case',
        'https://example.com:444/Case',
      ],
    );
  });

  test('explicit lists and empty lists survive both backup sections', () {
    for (final servers in <List<String>>[
      [_other, SponsorBlockServers.primary],
      [],
    ]) {
      final source = {
        SettingBoxKey.blockServers: servers,
        SettingBoxKey.blockServer: _private,
        SettingBoxKey.blockExtraServers: [_private],
      };
      final full = SettingsBackup.prepareForExport(source);
      expect(full[SettingBoxKey.blockServers], servers);
      final extra = SettingsBackup.prepareExPiliPlusForExport(source, const {});
      for (final imported in [
        SettingsBackup.prepareForImport(full),
        SettingsBackup.prepareForImport(const {}, exPiliPlus: extra),
      ]) {
        expect(imported[SettingBoxKey.blockServers], servers);
      }
    }
  });

  test(
    'legacy backup migration retains custom servers and validates entries',
    () {
      final source = {
        SettingBoxKey.blockServer: _private,
        SettingBoxKey.blockExtraServers: [_other, ' $_other/ '],
      };
      expect(
        SettingsBackup.prepareForImport(source)[SettingBoxKey.blockServers],
        [_private, _other],
      );
      expect(
        SettingsBackup.prepareForExport(source)[SettingBoxKey.blockServers],
        [_private, _other],
      );
      expect(
        SettingsBackup.prepareForImport(const {})[SettingBoxKey.blockServers],
        SponsorBlockServers.builtIn,
      );
      expect(
        SettingsBackup.prepareForImport({
          SettingBoxKey.blockServers: [null, 'file:///invalid', ' $_other/ '],
        })[SettingBoxKey.blockServers],
        [_other],
      );
    },
  );

  test(
    'deleting all servers prevents every implicit community request',
    () async {
      box.records[SettingBoxKey.blockServers] = <String>[];
      final adapter = _Adapter((_) => throw StateError('Unexpected request'));
      client.httpClientAdapter = adapter;
      Request.dio.httpClientAdapter = adapter;
      expect(
        await SponsorBlock.getSkipSegments(
          bvid: 'BVtest',
          cid: 123,
          client: client,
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
        ),
        isA<Error>(),
      );
      expect(await SponsorBlock.userInfo(const []), isA<Error>());
      expect(await SponsorBlock.uptimeStatus(), isA<Error>());
      expect(
        await SponsorBlock.getPortVideo(bvid: 'BVtest', cid: 123),
        isA<Error>(),
      );
      expect(
        await SponsorBlock.postPortVideo(
          bvid: 'BVtest',
          cid: 123,
          ytbId: 'test',
          videoDuration: 100,
        ),
        isA<Error>(),
      );
      expect(
        await SponsorBlock.voteOnSponsorTime(uuid: 'test', type: 1),
        isA<Error>(),
      );
      expect(await SponsorBlock.viewedVideoSponsorTime('test'), isA<Error>());
      expect(adapter.requests, isEmpty);
    },
  );

  test(
    'one retained official server cannot re-add deleted read or write peers',
    () async {
      const retained = 'https://bsb.yqu.moe';
      box.records[SettingBoxKey.blockServers] = [retained];
      final adapter = _Adapter((_) => _plain('[]', 404));
      client.httpClientAdapter = adapter;
      await SponsorBlock.getSkipSegments(
        bvid: 'BVtest',
        cid: 123,
        client: client,
      );
      expect(adapter.requests.map((request) => request.uri.origin), [retained]);
      adapter.requests.clear();
      final pending = SponsorBlock.postSkipSegments(
        bvid: 'BVtest',
        cid: 123,
        videoDuration: 100,
        segments: [],
        client: client,
      );
      expect(await pending, isA<Error>());
      expect(adapter.requests.map((request) => request.uri.origin), [retained]);
    },
  );

  test(
    'removed official provenance is rejected for votes and skip reports',
    () async {
      box.records[SettingBoxKey.blockServers] = ['https://bsb.yqu.moe'];
      final adapter = _Adapter((_) => throw StateError('Unexpected request'));
      Request.dio.httpClientAdapter = adapter;
      expect(
        await SponsorBlock.voteOnSponsorTime(
          uuid: 'cached',
          type: 1,
          server: SponsorBlockServers.primary,
        ),
        isA<Error>(),
      );
      expect(
        await SponsorBlock.viewedVideoSponsorTime(
          'cached',
          server: SponsorBlockServers.primary,
        ),
        isA<Error>(),
      );
      expect(adapter.requests, isEmpty);
    },
  );

  test(
    'a removed official backup cannot start after a connection failure',
    () async {
      box.records[SettingBoxKey.blockServers] = [
        SponsorBlockServers.primary,
        'https://bsb.yqu.moe',
      ];
      final waiting = Completer<ResponseBody>();
      final adapter = _Adapter((_) => waiting.future);
      client.httpClientAdapter = adapter;
      final submission = SponsorBlock.postSkipSegments(
        bvid: 'BVtest',
        cid: 123,
        videoDuration: 100,
        segments: [],
        client: client,
      );
      while (adapter.requests.isEmpty) {
        await Future<void>.delayed(Duration.zero);
      }
      box.records[SettingBoxKey.blockServers] = <String>[];
      waiting.completeError(
        DioException(
          requestOptions: adapter.requests.single,
          type: DioExceptionType.connectionTimeout,
        ),
      );
      expect(await submission, isA<Error>());
      expect(adapter.requests, hasLength(1));
    },
  );

  test(
    'measurement returns HTTP elapsed time without video or account data',
    () async {
      final adapter = _Adapter((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return _plain('123.45');
      });
      client.httpClientAdapter = adapter;
      final elapsed = await SponsorBlock.measureServer(
        ' $_private/ ',
        client: client,
      );
      expect(elapsed, isNotNull);
      expect(elapsed, greaterThanOrEqualTo(const Duration(milliseconds: 10)));
      final request = adapter.requests.single;
      expect(request.uri.toString(), '$_private/api/status/uptime');
      expect(request.queryParameters, isEmpty);
      expect(request.data, isNull);
      expect(request.extra['account'], isA<NoAccount>());
      expect(request.connectTimeout, const Duration(seconds: 3));
      expect(
        request.headers.keys.map((key) => key.toLowerCase()),
        isNot(anyOf(contains('cookie'), contains('authorization'))),
      );
    },
  );

  test('measurement rejects invalid addresses and pre-cancelled checks without requests', () async {
    final adapter = _Adapter((_) => throw StateError('Unexpected request'));
    client.httpClientAdapter = adapter;
    expect(
      await SponsorBlock.measureServer('file:///tmp/test', client: client),
      isNull,
    );
    expect(
      await SponsorBlock.measureServer(
        _private,
        client: client,
        cancelToken: CancelToken()..cancel(),
      ),
      isNull,
    );
    expect(adapter.requests, isEmpty);
  });

  test(
    'unavailable and invalid measurement responses do not appear healthy',
    () async {
      for (final (data, status) in [
        ('Not found', 404),
        ('100', 503),
        ('<html>unexpected</html>', 200),
        ('NaN', 200),
        ('Infinity', 200),
        ('-1', 200),
      ]) {
        client.httpClientAdapter = _Adapter((_) => _plain(data, status));
        expect(
          await SponsorBlock.measureServer(_private, client: client),
          isNull,
        );
      }
    },
  );

  test(
    'measurement cancellation stops a check without waiting for deadline',
    () async {
      final waiting = Completer<ResponseBody>();
      final adapter = _Adapter((_) => waiting.future);
      client.httpClientAdapter = adapter;
      final token = CancelToken();
      final future = SponsorBlock.measureServer(
        _private,
        client: client,
        cancelToken: token,
      );
      while (adapter.requests.isEmpty) {
        await Future<void>.delayed(Duration.zero);
      }
      token.cancel('Page closed');
      expect(await future, isNull);
      await Future<void>.delayed(Duration.zero);
      expect(adapter.cancelled, hasLength(1));
      waiting.complete(_plain('100'));
    },
  );

  test(
    'measurement has an overall deadline even if transport never finishes',
    () async {
      final waiting = Completer<ResponseBody>();
      final adapter = _Adapter((_) => waiting.future);
      client.httpClientAdapter = adapter;
      final token = CancelToken();
      expect(
        await SponsorBlock.measureServer(
          _private,
          client: client,
          cancelToken: token,
        ).timeout(const Duration(seconds: 5)),
        isNull,
      );
      expect(token.isCancelled, isTrue);
      waiting.complete(_plain('100'));
    },
  );
}
