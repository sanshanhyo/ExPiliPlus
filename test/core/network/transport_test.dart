import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio_http2_adapter/dio_http2_adapter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/core/network/connection_policy.dart';
import 'package:yuri/core/network/transport.dart';

class _Client extends Fake implements HttpClient {
  @override
  Duration idleTimeout = Duration.zero;
  @override
  bool autoUncompress = true;
  @override
  bool Function(X509Certificate, String, int)? badCertificateCallback = (
    _,
    _,
    _,
  ) => true;
  @override
  String Function(Uri)? findProxy;
}

void main() {
  for (final proxy in [false, true]) {
    for (final trust in [false, true]) {
      test('HTTP/1 and HTTP/2 routing=$proxy certificate override=$trust', () {
        final policy = ConnectionPolicy(
          http2: true,
          allowInvalidCertificates: trust,
          useProxy: proxy,
          proxyHost: 'localhost',
          proxyPort: '8080',
        );
        final url = Uri.parse('https://example.invalid');
        final client = _Client();
        final settings = ClientSetting()..onBadCertificate = (_) => true;
        policy
          ..configureHttp1(client)
          ..configureHttp2(url, settings);
        expect(client.badCertificateCallback != null, trust);
        expect(settings.onBadCertificate != null, trust);
        expect(
          client.findProxy?.call(url),
          proxy ? 'PROXY localhost:8080' : null,
        );
        expect(
          settings.proxy,
          proxy ? Uri.parse('http://localhost:8080') : null,
        );
        expect(client.autoUncompress, isFalse);
      });
    }
  }

  test('invalid port is not routed through an unusable proxy', () {
    for (final port in ['', 'invalid', '0', '65536']) {
      final policy = ConnectionPolicy(
        http2: false,
        allowInvalidCertificates: false,
        useProxy: true,
        proxyHost: 'localhost',
        proxyPort: port,
      );
      expect(policy.proxy, isNull);
      final (client, manager) = policy.createPool();
      expect(manager, isNull);
      client.close(force: true);
    }
  });

  test(
    'transport preserves request options and reports only POST failures',
    () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid'));
      addTearDown(() => dio.close(force: true));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path == '/ok') {
              handler.resolve(Response(requestOptions: options, data: 'ok'));
            } else {
              handler.reject(
                DioException(
                  requestOptions: options,
                  response: Response(requestOptions: options, statusCode: 503),
                ),
              );
            }
          },
        ),
      );
      final notices = <String>[];
      final transport = RequestTransport(
        client: () => dio,
        errorMessage: (_) async => 'unavailable',
        onPostError: (e) => notices.add(e.requestOptions.path),
      );
      final ok = await transport.get<String>(
        '/ok',
        queryParameters: {'page': 2},
      );
      expect(ok.data, 'ok');
      expect(ok.requestOptions.queryParameters['page'], 2);
      final options = Options(extra: {'session': 22});
      for (final response in [
        await transport.get('/read', options: options),
        await transport.post('/write', options: options),
        await transport.request('/generic', options: options),
      ]) {
        expect(response.statusCode, 503);
        expect(response.data['message'], 'unavailable');
        expect(response.requestOptions.extra['session'], 22);
      }
      expect(notices, ['/write']);
    },
  );
}
