import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ex_piliplus/grpc/url.dart';
import 'package:ex_piliplus/http/constants.dart';
import 'package:ex_piliplus/http/retry_delay.dart';
import 'package:http2/http2.dart';
import 'package:dio_http2_adapter/dio_http2_adapter.dart';

/// Only these buffered, read-only RPCs can be replayed. Never infer safety
/// from POST, the hostname or a prefix alone.
class ReplyTransport extends Interceptor {
  ReplyTransport({
    required this.openAdapter,
    required this.log,
    required this.enabled,
    required this.delay,
    required this.sessionRevision,
  });

  final HttpClientAdapter Function() openAdapter;
  final void Function(String) log;
  final bool enabled;
  final Duration delay;
  final int Function() sessionRevision;
  final _sessions = Expando<int>();

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (isRead(options)) _sessions[options] = sessionRevision();
    handler.next(options);
  }

  static bool keepExistingList(Response<dynamic> response) =>
      const {-1, 502, 503, 504}.contains(response.statusCode) &&
      isRead(response.requestOptions);

  final _logged = <String, DateTime>{};

  static const _reads = {
    GrpcUrl.mainList,
    GrpcUrl.detailList,
    GrpcUrl.foldList,
    GrpcUrl.dialogList,
  };

  static bool isRead(RequestOptions options) =>
      options.method == 'POST' &&
      options.responseType == ResponseType.bytes &&
      options.contentType == 'application/grpc' &&
      options.data is Uint8List &&
      _reads.contains(options.uri.path) &&
      options.uri.toString() == HttpString.appBaseUrl + options.uri.path;

  static String? transientReason(DioException error) {
    if (error.response != null ||
        CancelToken.isCancel(error) ||
        error.type == DioExceptionType.badCertificate) {
      return null;
    }
    final cause = error.error;
    final description = (cause ?? error.message ?? '').toString().toUpperCase();
    if (description.contains('CERTIFICATE') ||
        description.contains('CERT_VERIFY')) {
      return null;
    }
    if (description.contains('BAD_RECORD_MAC')) return 'tls_bad_record_mac';
    if (cause is TlsException) return null;
    if (cause is SocketException || cause is TransportConnectionException) {
      return 'connection';
    }
    if (cause is HttpException &&
        (description.contains('CONNECTION CLOSED') ||
            description.contains('CONNECTION RESET'))) {
      return 'connection_closed';
    }
    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.connectionError => error.type.name,
      _ => null,
    };
  }

  // Only fixed endpoint names and bounded categories enter the application log.
  void _record(String method, String phase, String reason) {
    final key = 'Reply/$method $phase $reason';
    final now = DateTime.now();
    final last = _logged[key];
    if (last != null && now.difference(last) < const Duration(minutes: 1)) {
      return;
    }
    _logged[key] = now;
    try {
      log('Network $key');
    } catch (_) {
      // A diagnostic sink must never change request completion.
    }
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    if (!isRead(options) ||
        CancelToken.isCancel(err) ||
        options.cancelToken?.isCancelled == true) {
      return handler.next(err);
    }
    final method = options.uri.pathSegments.last;
    final reason = transientReason(err);
    if (!enabled || reason == null) {
      _record(method, 'failed', reason ?? err.type.name);
      return handler.next(err);
    }

    _record(method, 'retry', reason);
    if (delay > Duration.zero) await waitForRetry(delay, options.cancelToken);
    if (options.cancelToken?.cancelError case final cancelled?) {
      return handler.next(cancelled);
    }
    // Reject even a switch away and back to the same MID during backoff.
    if (_sessions[options] != sessionRevision()) {
      return handler.next(err);
    }
    // Reuse the already bound account, headers, request body and timeouts.
    // A private adapter has no previous connections, no retry interceptor
    // and does not reset other requests on the shared client.
    Dio? fresh;
    try {
      fresh = Dio()..httpClientAdapter = openAdapter();
      final result = await fresh.fetch<Uint8List>(
        options.copyWith(followRedirects: false, maxRedirects: 0),
      );
      _record(method, 'recovered', reason);
      handler.resolve(result);
    } on DioException catch (failure) {
      if (!CancelToken.isCancel(failure)) {
        _record(
          method,
          'retry_failed',
          transientReason(failure) ?? failure.type.name,
        );
      }
      handler.next(failure);
    } catch (_) {
      _record(method, 'retry_failed', 'adapter');
      handler.next(err);
    } finally {
      // Http2Adapter.close only closes its connection manager.
      if (fresh?.httpClientAdapter case Http2Adapter(:final fallbackAdapter)) {
        fallbackAdapter.close(force: true);
      }
      fresh?.close(force: true);
    }
  }
}
