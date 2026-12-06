import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/constants.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/sponsor_block.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/accounts/account_manager/account_mgr.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter_test/flutter_test.dart';

const _mirror = 'https://bsb.mugendaimewtype.com';
const _cid = 44167202203;

Map<String, dynamic> _segment({
  Object? cid = '44167202203',
  String category = 'sponsor',
  String action = 'skip',
  Object? range = const [305.772, 444.477],
  String uuid = 'community-segment',
}) => {
  'cid': cid,
  'category': category,
  'actionType': action,
  'segment': range,
  'UUID': uuid,
  'videoDuration': 1246.89,
  'votes': 0,
};

class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);
  final Future<ResponseBody> Function(RequestOptions) respond;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object value, [int status = 200]) => ResponseBody.fromString(
  jsonEncode(value),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('mirror address migration', () {
    test('fresh and old built-in settings use the replacement', () {
      expect(HttpString.sponsorBlockBaseUrl, _mirror);
      for (final value in <String?>[
        null,
        '',
        '   ',
        'https://www.bsbsb.top',
        'https://www.bsbsb.top/',
        'http://www.bsbsb.top',
        'https://bsbsb.top',
        'http://bsbsb.top/',
      ]) {
        expect(Pref.resolveBlockServer(value), _mirror, reason: '$value');
      }
    });

    test('custom providers survive migration', () {
      for (final value in [
        'https://my-provider.example',
        'https://my-provider.example/custom-path',
        'http://192.168.1.2:8080',
      ]) {
        expect(Pref.resolveBlockServer('  $value  '), value);
      }
    });
  });

  group('mirror segment parsing', () {
    test('retains community category and converts seconds to milliseconds', () {
      final items = SponsorBlock.parseSkipSegments(
        [_segment(category: 'selfpromo')],
        cid: _cid,
        durationMs: 1246890,
      );
      expect(items, hasLength(1));
      expect(items.single.category, 'selfpromo');
      expect(items.single.actionType, 'skip');
      expect(items.single.segment, [305772, 444477]);
      expect(items.single.uuid, 'community-segment');
    });

    test(
      'isolates parts and keeps valid records alongside corrupt records',
      () {
        final items = SponsorBlock.parseSkipSegments(
          [
            _segment(cid: '1', uuid: 'another-part'),
            _segment(range: [40, 30]),
            _segment(range: [-1, 30]),
            _segment(range: [30]),
            _segment(range: ['30', 60]),
            _segment(category: 'new-unknown-category'),
            _segment(action: 'new-unknown-action'),
            _segment(uuid: ''),
            null,
            'corrupt',
            _segment(),
          ],
          cid: _cid,
          durationMs: 1246890,
        );
        expect(items.map((item) => item.uuid), ['community-segment']);
      },
    );

    test('rejects non-finite and out-of-video boundaries', () {
      final items = SponsorBlock.parseSkipSegments(
        [
          _segment(range: [double.nan, 50]),
          _segment(range: [20, double.infinity]),
          _segment(range: [20, 1e308]),
          _segment(range: [1300, 1400]),
          _segment(),
        ],
        cid: _cid,
        durationMs: 1246890,
      );
      expect(items, hasLength(1));
    });

    test(
      'retains supported action types including a zero-length highlight',
      () {
        final items = SponsorBlock.parseSkipSegments(
          [
            _segment(action: 'mute', uuid: 'mute'),
            _segment(action: 'full', range: [0, 0], uuid: 'full'),
            _segment(
              category: 'poi_highlight',
              action: 'poi',
              range: [903.476, 903.476],
              uuid: 'highlight',
            ),
          ],
          cid: _cid,
          durationMs: 1246890,
        );
        expect(items.map((item) => item.actionType), ['full', 'mute', 'poi']);
        expect(items.last.segment, [903476, 903476]);
      },
    );

    test('bad top-level data and an empty successful query are harmless', () {
      for (final value in [null, {}, 'upstream error', <dynamic>[]]) {
        expect(
          SponsorBlock.parseSkipSegments(value, cid: _cid),
          isEmpty,
        );
      }
    });
  });

  group('mirror HTTP requests', () {
    late Dio dio;

    setUp(() => dio = Dio());
    tearDown(() => dio.close(force: true));

    test('queries exact BVID and CID with anonymous bounded options', () async {
      dio.interceptors.add(AccountManager());
      final adapter = _Adapter((options) async {
        expect(options.uri.host, 'bsb.mugendaimewtype.com');
        expect(options.uri.path, '/api/skipSegments');
        expect(options.queryParameters, {
          'videoID': 'BV1TfkWzgE9z',
          'cid': _cid,
        });
        expect(options.extra['account'], isA<NoAccount>());
        expect(
          options.headers.keys.map((key) => key.toLowerCase()),
          isNot(contains('cookie')),
        );
        expect(
          options.headers.keys.map((key) => key.toLowerCase()),
          isNot(contains('authorization')),
        );
        expect(
          options.receiveTimeout,
          lessThanOrEqualTo(const Duration(seconds: 5)),
        );
        return _json([_segment()]);
      });
      dio.httpClientAdapter = adapter;
      final result = await SponsorBlock.getSkipSegments(
        bvid: 'BV1TfkWzgE9z',
        cid: _cid,
        durationMs: 1246890,
        client: dio,
        server: _mirror,
      );
      expect(result, isA<Success>());
      expect(result.data.single.segment, [305772, 444477]);
      expect(adapter.requests, hasLength(1));
    });

    test('honors a custom provider', () async {
      dio.httpClientAdapter = _Adapter((options) async {
        expect(options.uri.host, 'custom.example');
        return _json([]);
      });
      final result = await SponsorBlock.getSkipSegments(
        bvid: 'BV1TfkWzgE9z',
        cid: _cid,
        client: dio,
        server: 'https://custom.example',
      );
      expect(result, isA<Success>());
      expect(result.data, isEmpty);
    });

    test('empty 200 and 404 both represent no community data', () async {
      for (final status in [200, 404]) {
        dio.httpClientAdapter = _Adapter((_) async => _json([], status));
        final result = await SponsorBlock.getSkipSegments(
          bvid: 'BV1TfkWzgE9z',
          cid: _cid,
          client: dio,
          server: _mirror,
        );
        expect(result, isA<Success>(), reason: '$status');
        expect(result.data, isEmpty);
      }
    });

    test(
      'blocked or malformed upstream is an error instead of valid data',
      () async {
        for (final response in [
          _json({'message': 'blocked'}, 403),
          _json({'message': 'wrong shape'}),
          ResponseBody.fromString('<html>Unavailable</html>', 503),
        ]) {
          dio.httpClientAdapter = _Adapter((_) async => response);
          final result = await SponsorBlock.getSkipSegments(
            bvid: 'BV1TfkWzgE9z',
            cid: _cid,
            client: dio,
            server: _mirror,
          );
          expect(result, isA<Error>());
        }
      },
    );

    test(
      'a network timeout is returned without throwing into playback',
      () async {
        dio.httpClientAdapter = _Adapter(
          (options) => Future.error(
            DioException(
              requestOptions: options,
              type: DioExceptionType.receiveTimeout,
            ),
          ),
        );
        final result = await SponsorBlock.getSkipSegments(
          bvid: 'BV1TfkWzgE9z',
          cid: _cid,
          client: dio,
          server: _mirror,
        );
        expect(result, isA<Error>());
      },
    );
  });
}
