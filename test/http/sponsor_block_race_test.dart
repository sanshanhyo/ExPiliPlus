import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/common/widgets/pair.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/http/sponsor_block.dart';
import 'package:ex_piliplus/http/sponsor_block_servers.dart';
import 'package:ex_piliplus/models/common/sponsor_block/action_type.dart';
import 'package:ex_piliplus/models/common/sponsor_block/post_segment_model.dart';
import 'package:ex_piliplus/models/common/sponsor_block/segment_type.dart';
import 'package:ex_piliplus/models_new/sponsor_block/segment_item.dart';
import 'package:ex_piliplus/services/smart_skip/fallback.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/accounts/account_manager/account_mgr.dart';
import 'package:ex_piliplus/utils/settings_backup.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

const _cid = 123;
const _video = 'BV1TfkWzgE9z';
const _custom = 'https://custom.example';
const _other = 'https://other.example';

Map<String, dynamic> _segment(String uuid, {Object? server}) => {
  'cid': '123',
  'category': 'sponsor',
  'actionType': 'skip',
  'segment': [1, 2],
  'UUID': uuid,
  'server': server,
};

ResponseBody _json(Object value, [int status = 200]) => ResponseBody.fromString(
  jsonEncode(value),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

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

class _Pending implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final replies = <String, Completer<ResponseBody>>{};
  final cancelled = <String>{};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    cancelFuture?.then((_) => cancelled.add(options.uri.origin));
    return (replies[options.uri.origin] ??= Completer<ResponseBody>()).future;
  }

  Future<void> waitFor(int count) async {
    for (var i = 0; i < 20 && requests.length < count; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(requests, hasLength(count));
  }

  void respond(String server, Object data, [int status = 200]) =>
      replies[server]!.complete(_json(data, status));

  void fail(String server, DioExceptionType type) {
    final request = requests.singleWhere((r) => r.uri.origin == server);
    replies[server]!.completeError(
      DioException(requestOptions: request, type: type),
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final box = _Box();
  late Dio dio;
  late _Pending adapter;

  setUpAll(() {
    GStorage.setting = box;
    Request();
    Request.dio.interceptors.clear();
  });
  setUp(() {
    box.records
      ..clear()
      ..[SettingBoxKey.blockUserID] = 'test-sponsorblock-user-id';
    dio = Dio();
    adapter = _Pending();
    dio.httpClientAdapter = adapter;
  });
  tearDown(() => dio.close(force: true));

  Future<LoadingState<List<SegmentItemModel>>> lookup() =>
      SponsorBlock.getSkipSegments(bvid: _video, cid: _cid, client: dio);
  Future<LoadingState<List<SegmentItemModel>>> submit() =>
      SponsorBlock.postSkipSegments(
        bvid: _video,
        cid: _cid,
        videoDuration: 100,
        segments: [
          PostSegmentModel(
            segment: Pair(first: 1.0, second: 2.0),
            category: SegmentType.sponsor,
            actionType: ActionType.skip,
          ),
        ],
        client: dio,
      );

  test(
    'default mirrors start together; first valid nonempty result wins',
    () async {
      dio.interceptors.add(AccountManager());
      final future = lookup();
      await adapter.waitFor(4);
      expect(
        adapter.requests.map((r) => r.uri.origin).toSet(),
        SponsorBlockServers.builtIn.toSet(),
      );
      for (final request in adapter.requests) {
        expect(request.extra['account'], isA<NoAccount>());
        expect(request.queryParameters, {'videoID': _video, 'cid': _cid});
        expect(
          request.headers.keys.map((k) => k.toLowerCase()),
          isNot(anyOf(contains('cookie'), contains('authorization'))),
        );
      }
      adapter.respond(SponsorBlockServers.primary, [
        _segment('winner', server: 'https://forged.example'),
      ]);
      final result = await future;
      expect(result.data.map((i) => i.uuid), ['winner']);
      expect(result.data.single.server, SponsorBlockServers.primary);
      await Future<void>.delayed(Duration.zero);
      expect(adapter.cancelled, containsAll(SponsorBlockServers.builtIn));
    },
  );

  test(
    'empty and malformed responses wait for actual valid segments',
    () async {
      final future = lookup();
      await adapter.waitFor(4);
      adapter
        ..respond(SponsorBlockServers.builtIn[0], [])
        ..respond(SponsorBlockServers.builtIn[1], {'error': 'wrong shape'})
        ..respond(SponsorBlockServers.builtIn[2], [
          _segment('wrong-cid')..['cid'] = '999',
        ]);
      var completed = false;
      unawaited(future.then((_) => completed = true));
      await Future<void>.delayed(Duration.zero);
      expect(completed, isFalse);
      adapter.respond(SponsorBlockServers.builtIn[3], [_segment('fresh')]);
      expect((await future).data.single.uuid, 'fresh');
    },
  );

  test('a network failure cannot win or throw into playback', () async {
    final future = lookup();
    await adapter.waitFor(4);
    adapter
      ..fail(SponsorBlockServers.builtIn[0], DioExceptionType.receiveTimeout)
      ..respond(SponsorBlockServers.builtIn[1], [], 503)
      ..respond(SponsorBlockServers.builtIn[2], [_segment('winner')]);
    expect((await future).data.single.uuid, 'winner');
  });

  test(
    'all empty or failed lookups keep existing local fallback semantics',
    () async {
      final future = lookup();
      await adapter.waitFor(4);
      adapter
        ..respond(SponsorBlockServers.builtIn[0], [], 404)
        ..respond(SponsorBlockServers.builtIn[1], [], 503)
        ..respond(SponsorBlockServers.builtIn[2], [])
        ..respond(SponsorBlockServers.builtIn[3], {'error': 'wrong shape'});
      final result = await future;
      expect(result, isA<Success<List<SegmentItemModel>>>());
      expect(result.data, isEmpty);
      var calls = 0;
      Future<List<SegmentItemModel>> detect() async {
        calls++;
        return [
          SegmentItemModel.fromSmartSkip(
            cid: _cid,
            durationMs: 100000,
            startMs: 1000,
            endMs: 2000,
            autoEligible: false,
          ),
        ];
      }

      final enabled = await SmartSkipFallback.resolve(
        mirror: result,
        detectLocal: detect,
      );
      expect(calls, 1);
      expect(enabled.single.isLocal, isTrue);
      final disabled = await SmartSkipFallback.resolve(
        mirror: result,
        detectLocal: detect,
        localEnabled: () => false,
      );
      expect(disabled, isEmpty);
      expect(calls, 1);
    },
  );

  test('unresponsive services have a bounded total lookup deadline', () async {
    final future = lookup();
    await adapter.waitFor(4);
    expect(await future.timeout(const Duration(seconds: 8)), isA<Error>());
  });

  test('all failed lookups return an error', () async {
    final future = lookup();
    await adapter.waitFor(4);
    for (final server in SponsorBlockServers.builtIn) {
      adapter.respond(server, [], 503);
    }
    expect(await future, isA<Error>());
  });

  test(
    'custom source stays exclusive without explicitly added services',
    () async {
      box.records[SettingBoxKey.blockServer] = _custom;
      final future = lookup();
      await adapter.waitFor(1);
      expect(adapter.requests.single.uri.origin, _custom);
      adapter.respond(_custom, [_segment('custom')]);
      expect((await future).data.single.server, _custom);
    },
  );

  test('extra sources are validated, normalized and deduplicated', () {
    expect(
      SponsorBlockServers.queryServers(_custom, [
        ' $_custom/ ',
        _other,
        '$_other/',
        '',
        'https://name:password@private.example',
        'https://bad.example?token=x',
        'https://bad.example#token',
        'file:///tmp/test',
      ]),
      [_custom, _other],
    );
    box.records[SettingBoxKey.blockExtraServers] = [null, 3, _other];
    expect(Pref.blockExtraServers, [_other]);
  });

  test(
    'winner is one service response and never merges competing segments',
    () async {
      box.records[SettingBoxKey.blockServer] = _custom;
      box.records[SettingBoxKey.blockExtraServers] = [_other];
      final future = lookup();
      await adapter.waitFor(2);
      adapter
        ..respond(_other, [_segment('first')])
        ..respond(_custom, [_segment('second')]);
      expect((await future).data.map((i) => i.uuid), ['first']);
    },
  );

  test(
    'all official aliases and forwarding mirrors submit only once',
    () async {
      box.records[SettingBoxKey.blockExtraServers] = [
        ...SponsorBlockServers.builtIn,
        'https://bsb.nekoha149.dpdns.org/',
        'https://bsb.konfan.cn',
        'http://bsb.prts.cc/',
      ];
      final future = submit();
      await adapter.waitFor(1);
      final writer = adapter.requests.single.uri.origin;
      expect(SponsorBlockServers.builtIn, contains(writer));
      adapter.respond(writer, [_segment('posted')]);
      expect((await future).data.single.uuid, 'posted');
    },
  );

  test(
    'a successful official lookup supplies a healthy submission entry',
    () async {
      final query = lookup();
      await adapter.waitFor(4);
      adapter.respond('https://bsb.yqu.moe', [_segment('available')]);
      await query;
      adapter = _Pending();
      dio.httpClientAdapter = adapter;
      final posted = submit();
      await adapter.waitFor(1);
      expect(adapter.requests.single.uri.origin, 'https://bsb.yqu.moe');
      adapter.respond('https://bsb.yqu.moe', [_segment('posted')]);
      expect((await posted).data.single.server, 'https://bsb.yqu.moe');
    },
  );

  test(
    'an official connection timeout can use one same-upstream backup',
    () async {
      final future = submit();
      await adapter.waitFor(1);
      final first = adapter.requests.single.uri.origin;
      expect(adapter.requests.single.connectTimeout, isNotNull);
      expect(
        adapter.requests.single.connectTimeout,
        lessThan(const Duration(seconds: 2)),
      );
      adapter.fail(first, DioExceptionType.connectionTimeout);
      await adapter.waitFor(2);
      final backup = adapter.requests.last.uri.origin;
      expect(backup, isNot(first));
      adapter.respond(backup, [_segment('posted-backup')]);
      expect((await future).data.single.server, backup);
      expect(adapter.requests, hasLength(2));
    },
  );

  test(
    'an unknown official submission result is never sent to a backup',
    () async {
      final future = submit();
      await adapter.waitFor(1);
      adapter.fail(
        adapter.requests.single.uri.origin,
        DioExceptionType.receiveTimeout,
      );
      expect(await future, isA<Error>());
      expect(adapter.requests, hasLength(1));
    },
  );

  test(
    'independent uploads start together and return on first success',
    () async {
      box.records[SettingBoxKey.blockServer] = _custom;
      box.records[SettingBoxKey.blockExtraServers] = [_other, '$_other/'];
      dio.interceptors.add(AccountManager());
      final future = submit();
      await adapter.waitFor(2);
      for (final request in adapter.requests) {
        expect(request.method, 'POST');
        expect(request.followRedirects, isFalse);
        expect(request.extra['account'], isA<NoAccount>());
        expect(
          request.headers.keys.map((k) => k.toLowerCase()),
          isNot(anyOf(contains('cookie'), contains('authorization'))),
        );
        final payload = request.data is String
            ? jsonDecode(request.data as String) as Map
            : request.data as Map;
        expect(payload.keys.toSet(), {
          'videoID',
          'cid',
          'userID',
          'userAgent',
          'videoDuration',
          'segments',
        });
        expect(payload['userID'], 'test-sponsorblock-user-id');
      }
      adapter.respond(_other, [_segment('posted-other')]);
      final result = await future;
      expect(result.data.single.uuid, 'posted-other');
      expect(result.data.single.server, _other);
      expect(adapter.cancelled, isEmpty);
      // The slow service is still active after UI success, and its independent
      // error cannot overwrite or delay the result already returned.
      adapter.fail(_custom, DioExceptionType.receiveTimeout);
      await Future<void>.delayed(Duration.zero);
      expect(adapter.requests, hasLength(2));
      expect(result.data.single.uuid, 'posted-other');
    },
  );

  test('a failed submission waits for another success; never retries an unknown write', () async {
    box.records[SettingBoxKey.blockServer] = _custom;
    box.records[SettingBoxKey.blockExtraServers] = [_other];
    final future = submit();
    await adapter.waitFor(2);
    adapter
      ..fail(_custom, DioExceptionType.sendTimeout)
      ..respond(_other, [_segment('posted-other')]);
    expect((await future).data.single.uuid, 'posted-other');
    expect(adapter.requests, hasLength(2));
  });

  test('malformed and rejected submissions cannot report success', () async {
    box.records[SettingBoxKey.blockServer] = _custom;
    box.records[SettingBoxKey.blockExtraServers] = [_other];
    final future = submit();
    await adapter.waitFor(2);
    adapter
      ..respond(_custom, {'unexpected': true})
      ..respond(_other, [], 429);
    expect(await future, isA<Error>());
    expect(adapter.requests, hasLength(2));
  });

  test(
    'votes and skip statistics return only to the winning configured source',
    () async {
      box.records[SettingBoxKey.blockServer] = _custom;
      box.records[SettingBoxKey.blockExtraServers] = [_other];
      Request.dio.httpClientAdapter = adapter;
      final vote = SponsorBlock.voteOnSponsorTime(
        uuid: 'winner',
        type: 1,
        server: _other,
      );
      await adapter.waitFor(1);
      expect(adapter.requests.single.uri.origin, _other);
      expect(adapter.requests.single.uri.path, '/api/voteOnSponsorTime');
      expect(adapter.requests.single.queryParameters['UUID'], 'winner');
      adapter.respond(_other, {});
      expect(await vote, isA<Success<void>>());
      adapter = _Pending();
      Request.dio.httpClientAdapter = adapter;
      final viewed = SponsorBlock.viewedVideoSponsorTime(
        'winner',
        server: _other,
      );
      await adapter.waitFor(1);
      expect(adapter.requests.single.uri.origin, _other);
      expect(adapter.requests.single.uri.path, '/api/viewedVideoSponsorTime');
      adapter.respond(_other, {});
      expect(await viewed, isA<Success<void>>());
    },
  );

  test(
    'cached provenance survives a round trip and rejects removed services',
    () async {
      final item = SponsorBlock.parseSkipSegments(
        [
          _segment('cached', server: _other),
        ],
        cid: _cid,
        server: _custom,
      ).single;
      final cached = SegmentItemModel.fromNormalizedJson(item.toJson());
      expect(cached.server, _custom);
      box.records[SettingBoxKey.blockServer] = _other;
      expect(
        await SponsorBlock.voteOnSponsorTime(
          uuid: cached.uuid,
          type: 1,
          server: cached.server,
        ),
        isA<Error>(),
      );
      expect(
        await SponsorBlock.viewedVideoSponsorTime(
          cached.uuid,
          server: cached.server,
        ),
        isA<Error>(),
      );
      expect(adapter.requests, isEmpty);
    },
  );

  test('additional services round-trip through settings backups without opting old users in', () {
    final exported = SettingsBackup.prepareExPiliPlusForExport({
      SettingBoxKey.blockExtraServers: [_custom, _other],
    }, const {});
    final imported = SettingsBackup.prepareForImport(
      const {},
      exPiliPlus: exported,
    );
    expect(imported[SettingBoxKey.blockExtraServers], [_custom, _other]);
    expect(
      SettingsBackup.prepareForExport(
        const {},
      )[SettingBoxKey.blockExtraServers],
      isEmpty,
    );
  });
}
