import 'dart:async';
import 'dart:convert';

import 'package:ex_piliplus/build_config.dart';
import 'package:ex_piliplus/common/constants.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/sponsor_block_api.dart';
import 'package:ex_piliplus/http/sponsor_block_servers.dart';
import 'package:ex_piliplus/services/sponsor_block_catalog_service.dart';
import 'package:ex_piliplus/models/common/sponsor_block/post_segment_model.dart';
import 'package:ex_piliplus/models/common/sponsor_block/action_type.dart';
import 'package:ex_piliplus/models/common/sponsor_block/segment_type.dart';
import 'package:ex_piliplus/models_new/sponsor_block/segment_item.dart';
import 'package:ex_piliplus/models_new/sponsor_block/user_info.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

/// https://github.com/BilibiliSponsorBlock/server
abstract final class SponsorBlock {
  static String get blockServer => Pref.blockServer;
  static (String, DateTime)? _availableOfficialServer;
  static final options = Options(
    followRedirects: true,
    extra: {'account': const NoAccount()},
    // https://github.com/hanydd/BilibiliSponsorBlock/wiki/API#1-%E5%85%AC%E7%94%A8%E5%8F%82%E6%95%B0
    headers: kDebugMode
        ? null
        : {
            'origin': Constants.appName,
            'x-ext-version': BuildConfig.versionName,
          },
    validateStatus: (status) => true,
  );

  static Error getErrMsg(Response res) {
    String statusMessage = switch (res.statusCode) {
      200 => '意料之外的响应',
      400 => '参数错误',
      403 => '被自动审核机制拒绝',
      404 => '未找到数据',
      409 => '重复提交',
      429 => '提交太快（触发速率控制）',
      500 => '服务器无法获取信息',
      -1 => res.data['message'].toString(), // DioException
      _ => res.statusMessage ?? res.statusCode.toString(),
    };
    if (res.statusCode != null && res.statusCode != -1) {
      final data = res.data;
      if (res.statusCode == 200 ||
          (data is String && data.isNotEmpty && data.length < 200)) {
        statusMessage = '$statusMessage：$data';
      }
    }
    return Error(statusMessage, code: res.statusCode);
  }

  static String _api(String url, [String? server]) =>
      '${(server ?? blockServer).replaceFirst(RegExp(r'/+$'), '')}/api/$url';

  static String? _interactionServer(String? server) {
    if (server == null) return Pref.blockWritableServers.firstOrNull;
    final normalized = SponsorBlockServers.normalize(server);
    return Pref.blockWritableServers.contains(normalized) ? normalized : null;
  }

  /// Measures a public compatibility endpoint without sending user identifiers.
  /// Older servers support this endpoint even when capabilities are unavailable.
  static Future<Duration?> measureServer(
    String server, {
    CancelToken? cancelToken,
    Dio? client,
  }) async {
    final normalized = SponsorBlockServers.normalize(server);
    if (normalized == null || cancelToken?.isCancelled == true) return null;
    final token = cancelToken ?? CancelToken();
    final stopwatch = Stopwatch()..start();
    final timeout = SponsorBlockCatalogService.instance.timeout;
    try {
      final response = await (client ?? Request.dio)
          .get<String>(
            _api(SponsorBlockApi.uptimeStatus, normalized),
            options: options.copyWith(
              responseType: ResponseType.plain,
              connectTimeout: timeout,
              sendTimeout: timeout,
              receiveTimeout: timeout,
            ),
            cancelToken: token,
          )
          .timeout(
            timeout,
            onTimeout: () {
              token.cancel('SponsorBlock server measurement timed out');
              throw TimeoutException(
                'SponsorBlock server measurement timed out',
              );
            },
          );
      final uptime = num.tryParse(response.data?.trim() ?? '');
      return !token.isCancelled &&
              response.statusCode == 200 &&
              uptime != null &&
              uptime.isFinite &&
              uptime >= 0
          ? stopwatch.elapsed
          : null;
    } on DioException {
      return null;
    } on TimeoutException {
      return null;
    } on FormatException {
      return null;
    } finally {
      stopwatch.stop();
    }
  }

  static Future<LoadingState<List<SegmentItemModel>>> getSkipSegments({
    required String bvid,
    required int cid,
    int? durationMs,
    Dio? client,
    String? server,
  }) async {
    if (bvid.isEmpty || cid <= 0) return const Success([]);
    final servers = server == null ? Pref.blockServers : [server];
    final tokens = [for (final _ in servers) CancelToken()];
    final result = await _firstSuccess([
      for (var i = 0; i < servers.length; i++)
        _getSkipSegments(
          bvid: bvid,
          cid: cid,
          durationMs: durationMs,
          client: client ?? Request.dio,
          server: servers[i],
          cancelToken: tokens[i],
        ),
    ], accept: (items) => items.isNotEmpty);
    for (final token in tokens) {
      if (!token.isCancelled) token.cancel('Another SponsorBlock server won');
    }
    return result;
  }

  /// An empty mirror may lag behind its upstream, so it cannot win a lookup
  /// while another mirror is still returning actual segments.
  static Future<LoadingState<T>> _firstSuccess<T>(
    List<Future<LoadingState<T>>> requests, {
    bool Function(T)? accept,
  }) {
    if (requests.isEmpty) {
      return Future.value(const Error('No SponsorBlock server configured'));
    }
    final result = Completer<LoadingState<T>>();
    var pending = requests.length;
    Success<T>? empty;
    Error? failure;
    void complete(LoadingState<T> response) {
      if (result.isCompleted) return;
      if (response case Success<T>()) {
        if (accept?.call(response.response) ?? true) {
          result.complete(response);
          return;
        }
        empty ??= response;
      } else if (response case Error()) {
        failure ??= response;
      }
      if (--pending == 0) {
        result.complete(
          empty ?? failure ?? const Error('SponsorBlock unavailable'),
        );
      }
    }

    for (final request in requests) {
      unawaited(
        request.then<void>(
          complete,
          onError: (Object _, StackTrace _) =>
              complete(const Error('SponsorBlock unavailable')),
        ),
      );
    }
    return result.future;
  }

  static Future<LoadingState<List<SegmentItemModel>>> _getSkipSegments({
    required String bvid,
    required int cid,
    required int? durationMs,
    required Dio client,
    required String server,
    required CancelToken cancelToken,
  }) async {
    try {
      final res = await client
          .get<dynamic>(
            _api(SponsorBlockApi.skipSegments, server),
            queryParameters: {'videoID': bvid, 'cid': cid},
            options: options.copyWith(
              receiveTimeout: const Duration(seconds: 5),
              sendTimeout: const Duration(seconds: 5),
            ),
            cancelToken: cancelToken,
          )
          .timeout(
            const Duration(seconds: 6),
            onTimeout: () {
              cancelToken.cancel('SponsorBlock lookup timed out');
              throw TimeoutException('SponsorBlock lookup timed out');
            },
          );
      if (res.statusCode == 404) {
        _recordAvailable(server);
        return const Success([]);
      }
      if (res.statusCode == 200 && res.data is List) {
        final items = parseSkipSegments(
          res.data,
          cid: cid,
          durationMs: durationMs,
          server: server,
        );
        if (items.isNotEmpty || (res.data as List).isEmpty) {
          _recordAvailable(server);
        }
        return Success(items);
      }
      return getErrMsg(res);
    } on DioException catch (error) {
      return Error(
        'SponsorBlock unavailable',
        code: error.response?.statusCode,
      );
    } on TimeoutException {
      return const Error('SponsorBlock lookup timed out');
    } on FormatException {
      return const Error('Invalid SponsorBlock server response');
    }
  }

  static void _recordAvailable(String server) {
    if (SponsorBlockServers.isOfficial(server)) {
      _availableOfficialServer = (server, DateTime.now());
    }
  }

  /// Validates remote records independently so one bad row cannot break playback.
  static List<SegmentItemModel> parseSkipSegments(
    dynamic data, {
    required int cid,
    int? durationMs,
    String? server,
  }) {
    if (data is! List) return const [];
    final segments = <SegmentItemModel>[];
    final seen = <String>{};
    for (final item in data) {
      if (item is! Map) continue;
      final category = SegmentType.values
          .where((type) => type.name == item['category'])
          .firstOrNull;
      final action = ActionType.values
          .where((type) => type.name == (item['actionType'] ?? 'skip'))
          .firstOrNull;
      final range = item['segment'];
      final uuid = item['UUID'];
      final recordCid = item['cid'];
      if (category == null ||
          action == null ||
          !category.toActionType.contains(action) ||
          range is! List ||
          range.length != 2 ||
          uuid is! String ||
          uuid.isEmpty ||
          (recordCid != null && int.tryParse(recordCid.toString()) != cid)) {
        continue;
      }
      final start = range[0];
      final end = range[1];
      if (start is! num ||
          end is! num ||
          !start.isFinite ||
          !end.isFinite ||
          start < 0 ||
          end < start ||
          end * 1000 > 0x1fffffffffffff) {
        continue;
      }
      final startMs = (start * 1000).round();
      final endMs = (end * 1000).round();
      if (switch (action) {
        ActionType.skip || ActionType.mute => endMs <= startMs,
        ActionType.poi => endMs != startMs,
        ActionType.full => startMs != 0 || endMs != 0,
      }) {
        continue;
      }
      final remoteDuration = item['videoDuration'];
      final knownDuration = durationMs != null && durationMs > 0
          ? durationMs
          : remoteDuration is num &&
                remoteDuration.isFinite &&
                remoteDuration > 0 &&
                remoteDuration * 1000 <= 0x1fffffffffffff
          ? (remoteDuration * 1000).round()
          : null;
      if (knownDuration != null && endMs > knownDuration) continue;
      if (!seen.add(uuid)) continue;
      segments.add(
        SegmentItemModel(
          cid: cid.toString(),
          category: category.name,
          actionType: action.name,
          segment: [startMs, endMs],
          uuid: uuid,
          videoDuration: knownDuration,
          votes: item['votes'] is int ? item['votes'] as int : null,
          server: server,
        ),
      );
    }
    return segments..sort((a, b) => a.segment[0].compareTo(b.segment[0]));
  }

  static Future<LoadingState<void>> voteOnSponsorTime({
    required String uuid,
    int? type,
    SegmentType? category,
    String? server,
  }) async {
    assert((type == null) != (category == null));
    final target = _interactionServer(server);
    if (target == null) {
      return const Error('SponsorBlock source is no longer configured');
    }
    final res = await Request().post(
      _api(SponsorBlockApi.voteOnSponsorTime, target),
      queryParameters: {
        'UUID': uuid,
        'type': ?type,
        'category': ?category?.name,
        'userID': Pref.blockUserID,
      },
      options: options.copyWith(followRedirects: false),
    );
    return res.statusCode == 200 ? const Success(null) : getErrMsg(res);
  }

  static Future<LoadingState<void>> viewedVideoSponsorTime(
    String uuid, {
    String? server,
  }) async {
    final target = _interactionServer(server);
    if (target == null) {
      return const Error('SponsorBlock source is no longer configured');
    }
    final res = await Request().post(
      _api(SponsorBlockApi.viewedVideoSponsorTime, target),
      data: {'UUID': uuid},
      options: options.copyWith(followRedirects: false),
    );
    return res.statusCode == 200 ? const Success(null) : getErrMsg(res);
  }

  static Future<LoadingState<void>> uptimeStatus() async {
    if (blockServer.isEmpty) {
      return const Error('No SponsorBlock server configured');
    }
    final res = await Request().get(
      _api(SponsorBlockApi.uptimeStatus),
      options: options,
    );
    if (res.statusCode == 200 &&
        res.data is String &&
        Utils.isStringNumeric(res.data)) {
      return const Success(null);
    }
    return getErrMsg(res);
  }

  static Future<LoadingState<UserInfo>> userInfo(
    List<String> query, {
    String? userId,
  }) async {
    final target = _interactionServer(null);
    if (target == null) {
      return const Error('No SponsorBlock upload server configured');
    }
    final res = await Request().get(
      _api(SponsorBlockApi.userInfo, target),
      queryParameters: {
        'userID': userId ?? Pref.blockUserID,
        'values': jsonEncode(query),
      },
      options: options.copyWith(followRedirects: false),
    );
    if (res.statusCode == 200) {
      return Success(UserInfo.fromJson(res.data));
    }
    return getErrMsg(res);
  }

  static Future<LoadingState<List<SegmentItemModel>>> postSkipSegments({
    required String bvid,
    required int cid,
    required double videoDuration,
    required List<PostSegmentModel> segments,
    Dio? client,
    String? server,
  }) {
    final writable = Pref.blockWritableServers;
    final queryServers = server == null
        ? writable
        : writable.contains(server)
        ? [server]
        : <String>[];
    final available = _availableOfficialServer;
    final servers = SponsorBlockServers.submissionServers([
      if (available != null &&
          DateTime.now().difference(available.$2) <
              const Duration(minutes: 1) &&
          queryServers.contains(available.$1))
        available.$1,
      ...queryServers,
    ]);
    // Snapshot before returning to the editor, which clears its segment list on
    // the first success. Other explicitly configured services finish in the
    // background and never delay or replace that success.
    final payload = {
      'videoID': bvid,
      'cid': cid.toString(),
      'userID': Pref.blockUserID,
      'userAgent': kDebugMode
          ? Constants.userAgent
          : '${Constants.appName}/${BuildConfig.versionName}',
      'videoDuration': videoDuration,
      'segments': segments
          .map(
            (item) => {
              'segment': [item.segment.first, item.segment.second],
              'category': item.category.name,
              'actionType': item.actionType.name,
            },
          )
          .toList(),
    };
    return _firstSuccess([
      for (final target in servers)
        _postSkipSegments(
          client: client ?? Request.dio,
          server: target,
          payload: payload,
          cid: cid,
          durationMs: (videoDuration * 1000).round(),
          backups: SponsorBlockServers.isOfficial(target)
              ? queryServers
                    .where(
                      (item) =>
                          item != target &&
                          SponsorBlockServers.isOfficial(item),
                    )
                    .toList()
              : const [],
          deadline: DateTime.now().add(const Duration(seconds: 6)),
        ),
    ]);
  }

  static Future<LoadingState<List<SegmentItemModel>>> _postSkipSegments({
    required Dio client,
    required String server,
    required Map<String, dynamic> payload,
    required int cid,
    required int durationMs,
    required List<String> backups,
    required DateTime deadline,
  }) async {
    final remaining = deadline.difference(DateTime.now());
    if (remaining <= Duration.zero) {
      return const Error('SponsorBlock submission timed out');
    }
    final cancelToken = CancelToken();
    try {
      final res = await client
          .post<dynamic>(
            _api(SponsorBlockApi.skipSegments, server),
            data: payload,
            options: options.copyWith(
              followRedirects: false,
              connectTimeout: Duration(
                microseconds: remaining.inMicroseconds ~/ (backups.length + 1),
              ),
              sendTimeout: const Duration(seconds: 5),
              receiveTimeout: const Duration(seconds: 5),
            ),
            cancelToken: cancelToken,
          )
          .timeout(
            remaining,
            onTimeout: () {
              cancelToken.cancel('SponsorBlock submission timed out');
              throw TimeoutException('SponsorBlock submission timed out');
            },
          );
      if (res.statusCode == 200 && res.data is List) {
        final items = parseSkipSegments(
          res.data,
          cid: cid,
          durationMs: durationMs,
          server: server,
        );
        if (items.isNotEmpty || (res.data as List).isEmpty) {
          return Success(items);
        }
        return const Error('Invalid SponsorBlock server response');
      }
      return getErrMsg(res);
    } on DioException catch (error) {
      // A connection timeout occurs before the HTTP submission can be sent.
      // Send/receive timeouts and HTTP failures have unknown commit state and
      // must never be retried through another hostname.
      if (error.type == DioExceptionType.connectionTimeout &&
          backups.isNotEmpty) {
        final configured = Pref.blockWritableServers;
        final remainingBackups = backups.where(configured.contains).toList();
        if (remainingBackups.isEmpty) {
          return const Error('SponsorBlock source is no longer configured');
        }
        return _postSkipSegments(
          client: client,
          server: remainingBackups.first,
          payload: payload,
          cid: cid,
          durationMs: durationMs,
          backups: remainingBackups.skip(1).toList(),
          deadline: deadline,
        );
      }
      return Error(
        'SponsorBlock submission unavailable',
        code: error.response?.statusCode,
      );
    } on TimeoutException {
      // A timeout does not prove that the upstream rejected the submission.
      // Retrying through another alias could submit it a second time.
      return const Error('SponsorBlock submission timed out');
    } on FormatException {
      return const Error('Invalid SponsorBlock server response');
    }
  }

  /// {
  ///   "bvID": string,     // B站视频BVID
  ///   "cid": string,      // 视频CID
  ///   "ytbID": string,    // YouTube视频ID
  ///   "UUID": string,     // 绑定记录的UUID（不是视频中片段的UUID，是绑定记录本身的UUID）
  ///   "votes": int,       // 绑定记录的投票数
  ///   "locked": int,      // 绑定记录是否锁定
  /// }
  /// TODO: show port video info dialog
  static Future<LoadingState<String>> getPortVideo({
    required String bvid,
    required int cid,
  }) async {
    if (blockServer.isEmpty) {
      return const Error('No SponsorBlock server configured');
    }
    final res = await Request().get(
      _api(SponsorBlockApi.portVideo),
      queryParameters: {'videoID': bvid, 'cid': cid.toString()},
      options: options,
    );

    if (res.statusCode == 200) {
      if (res.data case final Map<String, dynamic> data) {
        if (data['ytbID'] case String ytbId) {
          return Success(ytbId);
        }
      }
    }
    return getErrMsg(res);
  }

  static Future<LoadingState<String>> postPortVideo({
    required String bvid,
    required int cid,
    required String ytbId,
    required int videoDuration,
  }) async {
    final target = _interactionServer(null);
    if (target == null) {
      return const Error('No SponsorBlock upload server configured');
    }
    final res = await Request().post(
      _api(SponsorBlockApi.portVideo, target),
      data: {
        'bvID': bvid,
        'cid': cid.toString(),
        'ytbID': ytbId,
        'userID': Pref.blockUserID,
        'biliDuration': videoDuration,
      },
      options: options.copyWith(followRedirects: false),
    );

    if (res.statusCode == 200) {
      if (res.data case final Map<String, dynamic> data) {
        if (data['UUID'] case String uuid) {
          return Success(uuid);
        }
      }
    }
    return getErrMsg(res);
  }
}
