import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/api.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/http/retry_interceptor.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/accounts/account_manager/account_mgr.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

class _TimeoutAdapter implements HttpClientAdapter {
  _TimeoutAdapter({
    this.type = DioExceptionType.sendTimeout,
    this.failures = 1,
  });

  final DioExceptionType type;
  final int failures;
  int attempts = 0;
  final seenCookies = <String?>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    seenCookies.add(options.headers['cookie'] as String?);
    if (++attempts <= failures) {
      throw DioException(
        requestOptions: options,
        type: type,
      );
    }
    return ResponseBody.fromString('ok', 200);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('retry binds cookies once and preserves explicit cookies', () async {
    GStorage.setting = await Hive.openBox('test-settings', bytes: Uint8List(0));
    addTearDown(GStorage.setting.close);
    final adapter = _TimeoutAdapter(failures: 2);
    final dio = Dio()..httpClientAdapter = adapter;
    addTearDown(dio.close);
    dio.interceptors.addAll([RetryInterceptor(dio, 2, 0), AccountManager()]);
    final account = LoginAccount(
      BiliCookieJar.fromJson({'DedeUserID': '123456'}),
      null,
      null,
      {},
      'test',
    );
    await dio.get<String>(
      'https://api.bilibili.com/x/test',
      options: Options(
        extra: {'account': account},
        headers: {'cookie': 'test=caller'},
      ),
    );
    expect(adapter.seenCookies, hasLength(3));
    for (final header in adapter.seenCookies) {
      expect(header, contains('test=caller'));
      expect(RegExp('buvid3=').allMatches(header!), hasLength(1));
    }
  });

  testWidgets('account changes during backoff prevent replay', (tester) async {
    final adapter = _TimeoutAdapter();
    final dio = Dio()..httpClientAdapter = adapter;
    addTearDown(dio.close);
    var revision = 1;
    dio.interceptors.add(
      RetryInterceptor(dio, 2, 500, sessionRevision: (_) => revision),
    );
    final result = expectLater(
      dio.get<String>('https://offline.invalid'),
      throwsA(
        isA<DioException>().having(
          (e) => e.type,
          'type',
          DioExceptionType.cancel,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    revision++;
    await tester.pump(const Duration(seconds: 1));
    await result;
    expect(adapter.attempts, 1);
  });

  for (final path in [
    Api.recommendListWeb,
    Api.liveList,
    Api.memberInfo,
    Api.ugcUrl,
  ]) {
    testWidgets('recommendation account switch isolates $path', (tester) async {
      final adapter = _TimeoutAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      addTearDown(dio.close);
      dio.interceptors.add(
        RetryInterceptor(
          dio,
          2,
          500,
          sessionRevision: AccountManager.retryRevision,
        ),
      );
      final request = dio.get<String>(path);
      final recommendation =
          path == Api.recommendListWeb || path == Api.liveList;
      final result = expectLater(
        request,
        recommendation
            ? throwsA(
                isA<DioException>().having(
                  (e) => e.type,
                  'type',
                  DioExceptionType.cancel,
                ),
              )
            : completes,
      );
      await tester.pump(const Duration(milliseconds: 50));
      Accounts.recommendRevision.value++;
      await tester.pump(const Duration(seconds: 1));
      await result;
      expect(adapter.attempts, recommendation ? 1 : 2);
    });
  }

  for (final method in ['POST', 'PATCH', 'DELETE', 'PUT']) {
    test(
      '$method is never automatically replayed after ambiguous timeout',
      () async {
        final adapter = _TimeoutAdapter();
        final dio = Dio()..httpClientAdapter = adapter;
        dio.interceptors.add(RetryInterceptor(dio, 2, 0));
        await expectLater(
          dio.request<void>(
            'https://offline.invalid',
            options: Options(method: method),
          ),
          throwsA(isA<DioException>()),
        );
        expect(adapter.attempts, 1);
        dio.close();
      },
    );
  }
  test('GET still retries a transient timeout', () async {
    final adapter = _TimeoutAdapter();
    final dio = Dio()..httpClientAdapter = adapter;
    dio.interceptors.add(RetryInterceptor(dio, 2, 0));
    expect((await dio.get<String>('https://offline.invalid')).data, 'ok');
    expect(adapter.attempts, 2);
    dio.close();
  });

  for (final failures in [1, 2]) {
    test('GET retries receive timeout once ($failures failures)', () async {
      final adapter = _TimeoutAdapter(
        type: DioExceptionType.receiveTimeout,
        failures: failures,
      );
      final dio = Dio()..httpClientAdapter = adapter;
      addTearDown(dio.close);
      dio.interceptors.add(RetryInterceptor(dio, 3, 0));
      final request = dio.get<String>('https://offline.invalid');
      if (failures == 1) {
        expect((await request).data, 'ok');
      } else {
        await expectLater(request, throwsA(isA<DioException>()));
      }
      expect(adapter.attempts, 2);
    });
  }

  test('a GET with a body is not replayed on receive timeout', () async {
    final adapter = _TimeoutAdapter(type: DioExceptionType.receiveTimeout);
    final dio = Dio()..httpClientAdapter = adapter;
    addTearDown(dio.close);
    dio.interceptors.add(RetryInterceptor(dio, 2, 0));
    await expectLater(
      dio.get<String>('https://offline.invalid', data: 'payload'),
      throwsA(isA<DioException>()),
    );
    expect(adapter.attempts, 1);
  });

  testWidgets('cancellation during backoff skips the retry pipeline', (
    tester,
  ) async {
    final adapter = _TimeoutAdapter();
    final dio = Dio()..httpClientAdapter = adapter;
    addTearDown(dio.close);
    var dispatched = 0;
    dio.interceptors.addAll([
      RetryInterceptor(dio, 2, 500),
      InterceptorsWrapper(
        onRequest: (options, handler) {
          dispatched++;
          handler.next(options);
        },
      ),
    ]);
    final token = CancelToken();
    final result = expectLater(
      dio.get<String>('https://offline.invalid', cancelToken: token),
      throwsA(
        isA<DioException>().having(
          (e) => e.type,
          'type',
          DioExceptionType.cancel,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(adapter.attempts, 1);
    token.cancel();
    await tester.pump();
    await result;
    expect(dispatched, 1);
  });
}
