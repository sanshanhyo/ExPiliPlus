import 'dart:io';

import 'package:ex_piliplus/http/retry_delay.dart';

import 'package:dio/dio.dart';
import 'package:http2/http2.dart';

class RetryInterceptor extends Interceptor {
  final Dio _client;
  final int _count;
  final int _delay;

  final Object Function(RequestOptions)? sessionRevision;
  final _sessions = Expando<Object>();

  RetryInterceptor(
    this._client,
    this._count,
    this._delay, {
    this.sessionRevision,
  });

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (sessionRevision case final revision?) {
      final current = revision(options);
      _sessions[options] ??= current;
      if (_sessions[options] != current) {
        return handler.reject(
          DioException.requestCancelled(
            requestOptions: options,
            reason: 'Session changed',
            stackTrace: StackTrace.current,
          ),
        );
      }
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.requestOptions.responseType == ResponseType.stream) {
      return handler.next(err);
    }
    if (err.response != null) {
      final options = err.requestOptions;
      if (options.followRedirects && options.maxRedirects > 0) {
        final status = err.response!.statusCode;
        if (status != null && 300 <= status && status < 400) {
          var redirectUrl = err.response!.headers.value('location');
          if (redirectUrl != null) {
            var uri = Uri.parse(redirectUrl);
            if (!uri.hasScheme) {
              uri = options.uri.resolveUri(uri);
              redirectUrl = uri.toString();
            }
            (options..path = redirectUrl).maxRedirects--;
            if (status == 303) {
              options
                ..data = null
                ..method = 'GET';
            }
            _client
                .fetch(options)
                .then(
                  (i) => handler.resolve(
                    i
                      ..redirects.add(
                        RedirectRecord(status, options.method, uri),
                      )
                      ..isRedirect = true,
                  ),
                )
                .onError<DioException>((error, _) => handler.next(error));
            return;
          }
        }
      }
      return handler.next(err);
    } else {
      switch (err.type) {
        case DioExceptionType.connectionError:
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.unknown:
          final options = err.requestOptions;
          final retries = options.extra['_rt'] as int? ?? 0;
          // A receive timeout already consumed the full response deadline.
          // Allow a single recovery attempt for bodyless reads only.
          if (!const {'GET', 'HEAD', 'OPTIONS'}.contains(
                options.method.toUpperCase(),
              ) ||
              options.data != null ||
              retries >= _count ||
              (err.type == DioExceptionType.receiveTimeout && retries > 0) ||
              err.error is TransportConnectionException ||
              err.error is FormatException ||
              err.error is HandshakeException) {
            return handler.next(err);
          }
          options.extra['_rt'] = retries + 1;
          waitForRetry(
            Duration(milliseconds: (retries + 1) * _delay),
            options.cancelToken,
          ).then((_) {
            // Navigation may have cancelled the request during backoff.
            if (options.cancelToken?.cancelError case final cancelled?) {
              return handler.reject(cancelled);
            }
            _client
                .fetch(options)
                .then(handler.resolve)
                .onError<DioException>((error, _) => handler.reject(error));
          });
          return;
        default:
          return handler.next(err);
      }
    }
  }

  RetryInterceptor copyWith({Dio? client, int? count, int? delay}) => .new(
    client ?? _client,
    count ?? _count,
    delay ?? _delay,
    sessionRevision: sessionRevision,
  );
}
