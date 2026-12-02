import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/retry_interceptor.dart';
import 'package:flutter_test/flutter_test.dart';

class _TimeoutAdapter implements HttpClientAdapter {
  int attempts = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (++attempts == 1) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.sendTimeout,
      );
    }
    return ResponseBody.fromString('ok', 200);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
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
}
