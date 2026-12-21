import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/grpc/url.dart';
import 'package:ex_piliplus/http/constants.dart';
import 'package:ex_piliplus/http/reply_transport.dart';
import 'package:ex_piliplus/http/retry_interceptor.dart';
import 'package:ex_piliplus/utils/accounts/account_manager/account_mgr.dart';
import 'package:flutter_test/flutter_test.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.failure);
  final Object? failure;
  final requests = <RequestOptions>[];
  bool closed = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (failure case final error?) {
      if (error is DioExceptionType) {
        throw DioException(requestOptions: options, type: error);
      }
      throw error;
    }
    return ResponseBody.fromBytes([1, 2], 200);
  }

  @override
  void close({bool force = false}) => closed = true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const tls = HttpException('SSLV3_ALERT_BAD_RECORD_MAC secret?token=secret');
  late _Adapter first;
  late _Adapter second;
  late Dio dio;
  late List<String> logs;
  var revision = 0;

  void setup({
    Object failure = tls,
    Object? repeat,
    bool enabled = true,
    void Function()? onRetry,
  }) {
    first = _Adapter(failure);
    second = _Adapter(repeat);
    logs = [];
    dio = Dio()..httpClientAdapter = first;
    dio.interceptors
      ..add(RetryInterceptor(dio, 3, 0))
      ..add(
        ReplyTransport(
          openAdapter: () => second,
          log: (message) {
            logs.add(message);
            if (message.contains(' retry ')) onRetry?.call();
          },
          enabled: enabled,
          sessionRevision: () => revision,
          delay: Duration.zero,
        ),
      );
    addTearDown(() => dio.close(force: true));
  }

  Future<Response<Uint8List>> read(String path, {CancelToken? token}) =>
      dio.post<Uint8List>(
        path,
        data: Uint8List.fromList([42]),
        cancelToken: token,
        options: Options(
          headers: {'authorization': 'secret'},
          contentType: 'application/grpc',
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(seconds: 7),
        ),
      );

  const base = HttpString.appBaseUrl;
  const main = base + GrpcUrl.mainList;
  test('switching account during backoff invalidates the retry', () async {
    setup(onRetry: () => revision++);
    await expectLater(read(main), throwsA(isA<DioException>()));
    expect(first.requests, hasLength(1));
    expect(second.requests, isEmpty);
  });

  test('gateway failures preserve prior list but are never replayed', () async {
    setup(failure: DioExceptionType.badResponse);
    await expectLater(read(main), throwsA(isA<DioException>()));
    expect(second.requests, isEmpty);
    for (final status in [-1, 502, 503, 504, 400, 403, 200]) {
      final response = Response<void>(
        requestOptions: first.requests.single,
        statusCode: status,
      );
      expect(
        ReplyTransport.keepExistingList(response),
        [-1, 502, 503, 504].contains(status),
      );
    }
  });

  for (final path in [
    GrpcUrl.mainList,
    GrpcUrl.detailList,
    GrpcUrl.foldList,
    GrpcUrl.dialogList,
  ]) {
    test(
      'one fresh connection for $path, no raw error or identity in log',
      () async {
        setup();
        expect((await read(base + path)).data, [1, 2]);
        expect(first.requests, hasLength(1));
        expect(second.requests.single.data, [42]);
        expect(second.requests.single.headers['authorization'], 'secret');
        expect(
          second.requests.single.receiveTimeout,
          const Duration(seconds: 7),
        );
        expect(second.closed, isTrue);
        expect(first.closed, isFalse);
        expect(logs, hasLength(2));
        expect(logs.join(), isNot(contains('secret')));
        expect(logs.last, contains('recovered'));
      },
    );
  }
  test('repeat failure stops, rate limits and hides TLS text', () async {
    setup(repeat: tls);
    for (var i = 0; i < 2; i++) {
      await expectLater(read(main), throwsA(isA<DioException>()));
    }
    expect(first.requests, hasLength(2));
    expect(second.requests, hasLength(2));
    expect(logs, hasLength(2));
    expect(logs.last, contains('retry_failed'));
    expect(
      await AccountManager.dioError(
        DioException(requestOptions: first.requests.first, error: tls),
      ),
      isNot(contains('secret')),
    );
  });
  test('cancellation before retry prevents opening', () async {
    final token = CancelToken();
    setup(onRetry: token.cancel);
    await expectLater(
      read(main, token: token),
      throwsA(
        isA<DioException>().having(
          (e) => e.type,
          'cancel',
          DioExceptionType.cancel,
        ),
      ),
    );
    expect(second.requests, isEmpty);
  });
  test('no write or unrelated host/path is replayed', () async {
    setup();
    for (final path in [
      'https://example.com${GrpcUrl.mainList}',
      '$main?secret=yes',
      '$base${GrpcUrl.reply}/Add',
      base + GrpcUrl.translateReply,
    ]) {
      await expectLater(read(path), throwsA(isA<DioException>()));
    }
    expect(second.requests, isEmpty);
    expect(logs, isEmpty);
  });
  test(
    'no retries for certificate failures, business errors or disabled retries',
    () async {
      for (final failure in [
        const HandshakeException('CERTIFICATE_VERIFY_FAILED'),
        DioExceptionType.badCertificate,
        DioExceptionType.badResponse,
        DioExceptionType.cancel,
        tls,
      ]) {
        setup(failure: failure, enabled: failure != tls);
        await expectLater(read(main), throwsA(isA<DioException>()));
        expect(second.requests, isEmpty);
      }
    },
  );
}
