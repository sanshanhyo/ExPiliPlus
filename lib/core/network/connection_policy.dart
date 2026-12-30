import 'dart:io';

import 'package:dio/io.dart';
import 'package:dio_http2_adapter/dio_http2_adapter.dart';

/// Both protocols and their fallback use a single snapshot of the settings.
/// A proxy changes routing only. It does not imply trust in a certificate.
final class ConnectionPolicy {
  ConnectionPolicy({
    required this.http2,
    required this.allowInvalidCertificates,
    required bool useProxy,
    required String proxyHost,
    required String proxyPort,
  }) : proxy = useProxy ? _proxy(proxyHost, proxyPort) : null;

  static const _timeout = Duration(seconds: 15);
  final bool http2;
  final bool allowInvalidCertificates;
  final Uri? proxy;

  static Uri? _proxy(String host, String port) {
    final number = int.tryParse(port);
    if (number == null || number < 1 || number > 65535 || host.trim().isEmpty) {
      return null;
    }
    return Uri(scheme: 'http', host: host.trim(), port: number);
  }

  void configureHttp1(HttpClient client) {
    client
      ..idleTimeout = _timeout
      ..autoUncompress = false
      ..badCertificateCallback = allowInvalidCertificates
          ? (cert, host, port) => true
          : null;
    if (proxy case final uri?) {
      final host = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
      client.findProxy = (_) => 'PROXY $host:${uri.port}';
    }
  }

  void configureHttp2(Uri _, ClientSetting settings) {
    settings
      ..proxy = proxy
      ..onBadCertificate = allowInvalidCertificates ? (_) => true : null;
  }

  (IOHttpClientAdapter, ConnectionManager?) createPool() => (
    IOHttpClientAdapter(
      createHttpClient: () {
        final client = HttpClient();
        configureHttp1(client);
        return client;
      },
    ),
    http2
        ? ConnectionManager(
            idleTimeout: _timeout,
            onClientCreate: configureHttp2,
          )
        : null,
  );
}
