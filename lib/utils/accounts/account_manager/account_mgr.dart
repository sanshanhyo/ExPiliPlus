// edit from package:dio_cookie_manager
import 'dart:io';

import 'package:ex_piliplus/http/api.dart';
import 'package:ex_piliplus/http/reply_transport.dart';
import 'package:ex_piliplus/http/constants.dart';
import 'package:ex_piliplus/models/common/account_type.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/accounts/api_type.dart';
import 'package:ex_piliplus/utils/app_sign.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/string_ext.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

final _setCookieReg = RegExp('(?<=)(,)(?=[^;]+?=)');

class AccountManager extends Interceptor {
  AccountManager();

  // Dio retries reuse RequestOptions. Only merge the caller's cookies once,
  // never feed the cookie jar's previous output back into the next attempt.
  final _callerCookies = Expando<({String? value})>();

  static String get blockServer => Pref.blockServer;

  static String getCookies(List<Cookie> cookies) {
    // Sort cookies by path (longer path first).
    cookies.sort((a, b) {
      if (a.path == null && b.path == null) {
        return 0;
      } else if (a.path == null) {
        return -1;
      } else if (b.path == null) {
        return 1;
      } else {
        return b.path!.length.compareTo(a.path!.length);
      }
    });
    return cookies.map((cookie) => '${cookie.name}=${cookie.value}').join('; ');
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final path = options.path;

    final account = _bindRequestAccount(options);

    if (account is NoAccount || _skipCookie(path)) return handler.next(options);

    if (!account.isLogin && path == Api.heartBeat) {
      return handler.reject(
        DioException.requestCancelled(requestOptions: options, reason: null),
        false,
      );
    }

    final isApp = path.startsWith(HttpString.appBaseUrl);

    if (isApp && options.responseType == ResponseType.bytes) {
      options.headers.addAll(account.grpcHeaders);
      return handler.next(options);
    }

    options.headers
      ..addAll(account.headers)
      ..['referer'] ??= HttpString.baseUrl;

    // app端不需要管理cookie
    if (isApp) {
      // if (kDebugMode) debugPrint('is app: ${options.path}');
      final dataPtr = (options.method == 'POST' && options.data is Map
          ? (options.data as Map).cast<String, dynamic>()
          : options.queryParameters);
      if (dataPtr.isNotEmpty) {
        if (!account.accessKey.isNullOrEmpty) {
          dataPtr['access_key'] = account.accessKey!;
        }
        AppSign.appSign(dataPtr..remove('sign'));
        // if (kDebugMode) debugPrint(dataPtr.toString());
      }
      return handler.next(options);
    } else {
      account.cookieJar
          .loadForRequest(options.uri)
          .then((cookies) {
            final previousCookies = (_callerCookies[options] ??= (
              value: options.headers[HttpHeaders.cookieHeader] as String?,
            )).value;
            final newCookies = getCookies([
              ...?previousCookies
                  ?.split(';')
                  .where((e) => e.isNotEmpty)
                  .map(Cookie.fromSetCookieValue),
              ...cookies,
            ]);
            options.headers[HttpHeaders.cookieHeader] = newCookies.isNotEmpty
                ? newCookies
                : '';
            handler.next(options);
          })
          .catchError((Object e, StackTrace s) {
            final err = DioException(
              requestOptions: options,
              error: e,
              stackTrace: s,
            );
            handler.reject(err, true);
          });
    }
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    if (_boundRequestAccount(response.requestOptions) case final account?) {
      final future = _saveCookies(
        account,
        response,
      ).whenComplete(() => handler.next(response));
      assert(() {
        future.catchError(
          (Object e, StackTrace s) {
            throw DioException(
              requestOptions: response.requestOptions,
              error: e,
              stackTrace: s,
            );
          },
        );
        return true;
      }());
    } else {
      return handler.next(response);
    }
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final options = err.requestOptions;
    if (options.responseType == ResponseType.stream) {
      return handler.next(err);
    }

    if (options.method != 'POST') toast(err);

    if (err.response case final res?) {
      if (_boundRequestAccount(options) case final account?) {
        _saveCookies(account, res).then(
          (_) => handler.next(err),
          onError: (Object e, StackTrace s) => handler.next(
            DioException(
              requestOptions: options,
              error: e,
              stackTrace: s,
            ),
          ),
        );
        return;
      }
    }
    return handler.next(err);
  }

  static void toast(DioException err) {
    // Disposing a preview or superseding a request is expected control flow.
    // Keep propagating the cancellation to the caller, without a global toast.
    if (CancelToken.isCancel(err)) return;

    const skipShow = [
      'heartbeat',
      'history/report',
      'roomEntryAction',
      'seg.so',
      'online/total',
      'github',
      'hdslb.com',
      'biliimg.com',
      'site/getCoin',
    ];
    final uri = err.requestOptions.uri;
    String url = uri.toString();
    if (kDebugMode) debugPrint('🌹🌹ApiInterceptor: $url\n$err');
    if ((uri.host == 'bvc.bilivideo.com' && uri.path == '/pbp/data') ||
        skipShow.any(url.contains) ||
        (url.contains('skipSegments') && err.requestOptions.method == 'GET')) {
      // skip
    } else {
      dioError(err).then((res) => SmartDialog.showToast(res + url));
    }
  }

  static Future<void> _saveCookies(Account account, Response response) async {
    final setCookies = response.headers[HttpHeaders.setCookieHeader];
    if (setCookies == null || setCookies.isEmpty) {
      return;
    }
    final List<Cookie> cookies = setCookies
        .map((str) => str.split(_setCookieReg))
        .expand((cookie) => cookie)
        .where((cookie) => cookie.isNotEmpty)
        .map(Cookie.fromSetCookieValue)
        .toList();
    final statusCode = response.statusCode ?? 0;
    final locations = response.headers[HttpHeaders.locationHeader] ?? const [];
    final isRedirectRequest = statusCode >= 300 && statusCode < 400;
    final originalUri = response.requestOptions.uri;
    final realUri = originalUri.resolveUri(response.realUri);
    await account.cookieJar.saveFromResponse(realUri, cookies);
    if (isRedirectRequest && locations.isNotEmpty) {
      final originalUri = response.realUri;
      await Future.wait(
        locations.map(
          (location) => account.cookieJar.saveFromResponse(
            // Resolves the location based on the current Uri.
            originalUri.resolve(location),
            cookies,
          ),
        ),
      );
    }
    await account.onChange();
  }

  static bool _skipCookie(String path) {
    return (blockServer.isNotEmpty && path.startsWith(blockServer)) ||
        path.contains('hdslb.com') ||
        path.contains('biliimg.com');
  }

  static AccountType _role(String path) => AccountType.values.firstWhere(
    (i) => ApiType.apiTypeSet[i]?.contains(path) == true,
    orElse: () => AccountType.main,
  );

  static Account _findAccount(String path) => ApiType.loginApi.contains(path)
      ? AnonymousAccount()
      : Accounts.get(_role(path));

  static Object retryRevision(RequestOptions options) {
    final path = options.path;
    if (options.extra['account'] is NoAccount ||
        ApiType.loginApi.contains(path)) {
      return 0;
    }
    // History reads fall back to the main account during anonymous playback.
    if (path == Api.historyList ||
        path == Api.historyStatus ||
        path == Api.searchHistory) {
      return (
        Accounts.revisionFor(AccountType.heartbeat),
        Accounts.heartbeat is AnonymousAccount
            ? Accounts.mainRevision.value
            : null,
      );
    }
    final role = _role(path);
    return (role, Accounts.revisionFor(role));
  }

  static Account _bindRequestAccount(RequestOptions options) {
    assert(options.extra['account'] is Account?);
    return options.extra['account'] ??= _findAccount(options.path);
  }

  static Account? _boundRequestAccount(RequestOptions options) {
    final path = options.path;
    final account = options.extra['account'] as Account;
    if (account is NoAccount ||
        path.startsWith(HttpString.appBaseUrl) ||
        _skipCookie(path)) {
      return null;
    }
    return account;
  }

  static Future<String> dioError(DioException error) async {
    final l10n = Get.context?.l10n;
    switch (error.type) {
      case .badCertificate:
        return l10n?.networkBadCertificate ?? 'Invalid certificate';
      case .badResponse:
        return l10n?.networkServerError ?? 'Server error. Try again later';
      case .cancel:
        return l10n?.networkRequestCancelled ?? 'Request cancelled';
      case .connectionError:
        return l10n?.networkConnectionError ??
            'Connection error. Check your network settings';
      case .connectionTimeout:
        return l10n?.networkConnectionTimeout ??
            'Connection timed out. Check your network settings';
      case .receiveTimeout:
        return l10n?.networkResponseTimeout ??
            'Response timed out. Try again later';
      case .sendTimeout:
        return l10n?.networkSendTimeout ??
            'Request timed out. Check your network settings';
      case .transformTimeout:
        return l10n?.networkTransformTimeout ?? 'Response processing timed out';
      case .unknown:
        if (ReplyTransport.isRead(error.requestOptions) ||
            error.error is TlsException ||
            ReplyTransport.transientReason(error) == 'tls_bad_record_mac') {
          return l10n?.networkConnectionError ??
              'Connection error. Please try again';
        }
        return l10n?.networkUnknownError('${error.error}') ??
            'Network error: ${error.error}';
    }
  }
}
