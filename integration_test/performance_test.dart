import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/desktop_reply_selection.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/comment_plus_one_mode.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:nativeapi/nativeapi.dart' as nativeapi;
import 'package:window_manager/window_manager.dart' show WindowManager;

import 'support/rcmd_performance.dart';
import 'support/followed_uploader_filter_performance.dart';

const _commentCount = 500;
const _filterSamples = 31;
const _minimumFrames = 180;
final _frameP95LimitMs = double.parse(
  const String.fromEnvironment('PERF_FRAME_P95_MS', defaultValue: '32'),
);
final _frameMaxLimitMs = double.parse(
  const String.fromEnvironment('PERF_FRAME_MAX_MS', defaultValue: '250'),
);
const _slowFrameLimitMs = 50.0;
final _slowFrameRatioLimit = double.parse(
  const String.fromEnvironment('PERF_SLOW_FRAME_RATIO', defaultValue: '0.05'),
);
final _filterP95LimitMs = double.parse(
  const String.fromEnvironment('PERF_FILTER_P95_MS', defaultValue: '32'),
);
final _recommendationP95LimitMs = double.parse(
  const String.fromEnvironment(
    'PERF_RECOMMENDATION_P95_MS',
    defaultValue: '25',
  ),
);

class _MemoryBox implements Box<dynamic> {
  final Map<dynamic, dynamic> _values = {};

  @override
  dynamic get(dynamic key, {dynamic defaultValue}) =>
      _values.containsKey(key) ? _values[key] : defaultValue;

  @override
  Future<void> put(dynamic key, dynamic value) async => _values[key] = value;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// The reaction row initializes the anonymous account. Fulfil its device-cookie
// request locally, and retain unexpected requests so they fail the benchmark.
class _OfflineAdapter implements HttpClientAdapter {
  final List<String> unexpectedRequests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.uri.path != '/x/frontend/finger/spi') {
      unexpectedRequests.add(options.uri.path);
    }
    return ResponseBody.fromString(
      '{"code":0,"data":{"b_3":"performance-fixture","b_4":"performance-fixture"}}',
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

ReplyInfo _comment(int index, {bool filtering = false, bool child = false}) {
  final blockedName = filtering && index % 5 == 0;
  final blockedKeyword = filtering && index % 7 == 0;
  final longUid = filtering && index % 11 == 0;
  return ReplyInfo(
    id: Int64(index + (child ? 10000 : 1)),
    oid: Int64(1001),
    type: Int64.ONE,
    mid: Int64(longUid ? 12345678901 : index + 100),
    ctime: Int64(1733011200),
    member: Member(
      name: blockedName ? 'blocked-author $index' : 'Viewer $index',
      face: '',
      level: Int64(4),
    ),
    content: Content(
      message:
          '${blockedKeyword ? 'blocked-keyword ' : ''}'
          'Comment $index. The video explains a detailed example with clear '
          'steps and useful observations. '
          '${child ? 'I tried this example as well.' : List.filled(3 + index % 4, 'The next section adds context to this discussion. ').join()}',
    ),
    like: Int64(index * 13),
    count: child || filtering ? Int64.ZERO : Int64.TWO,
    replies: child || filtering
        ? const []
        : [
            _comment(index * 2, child: true),
            _comment(index * 2 + 1, child: true),
          ],
  );
}

void _configureFilters() {
  ReplyGrpc.replyUsernameFilterList = [
    'blocked-author',
    for (var i = 0; i < 63; i++) 'muted-author-$i-',
  ].join('|');
  ReplyGrpc.replyUidLengthLimit = 10;
  ReplyGrpc.replyRegExp = RegExp(
    'blocked-keyword|spam-promotion|unwanted-advertisement',
    caseSensitive: false,
  );
  ReplyGrpc.enableFilter = true;
  ReplyGrpc.antiGoodsReply = true;
  ReplyGrpc.blockAtOnlyReply = true;
  ReplyGrpc.blockReplyAtCount = 8;
}

double _percentile(List<double> values, double percentile) {
  final sorted = values.toList()..sort();
  return sorted[(percentile * sorted.length).ceil() - 1];
}

Map<String, Object> _durationSummary(List<double> values) => {
  'sample_count': values.length,
  'p50_ms': _percentile(values, 0.50),
  'p95_ms': _percentile(values, 0.95),
  'max_ms': values.reduce(math.max),
};

Future<void> _scroll(WidgetTester tester, ScrollController controller) async {
  // Two directions exercise creation, disposal and revisiting of real rows.
  for (var i = 0; i < 2; i++) {
    final target = i == 0 ? 4500.0 : 0.0;
    await controller.animateTo(
      target,
      duration: const Duration(seconds: 3),
      curve: Curves.linear,
    );
    await tester.pumpAndSettle();
    expect(controller.offset, closeTo(target, 1));
    expect(find.byType(ReplyItemGrpc), findsWidgets);
    expect(
      find.byKey(const ValueKey('comment-0')),
      i == 0 ? findsNothing : findsOneWidget,
    );
  }
}

// Some desktop embedders do not deliver engine FrameTiming. This opt-in
// probe measures only synchronous framework build/layout/paint work. It
// neither reports raster timings nor substitutes them in the standard CI gate.
const _frameworkOnly = bool.fromEnvironment('PERF_FRAMEWORK_ONLY');

class _ProfileBinding extends IntegrationTestWidgetsFlutterBinding {
  final drawMs = <double>[];
  bool measuring = false;

  @override
  void drawFrame() {
    if (!measuring) return super.drawFrame();
    final clock = Stopwatch()..start();
    super.drawFrame();
    clock.stop();
    drawMs.add(clock.elapsedMicroseconds / 1000.0);
  }
}

void main() {
  final binding = _ProfileBinding()
    ..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('profile comment filtering and comment list scrolling', (
    tester,
  ) async {
    // The integration entry bypasses main() and its desktop window setup.
    // In particular AppKit can restore a collapsed window with a zero-height
    // Flutter surface, leaving every animation waiting for the next frame.
    if (Platform.isMacOS) {
      WindowManager.instance.getCurrent()
        ?..bounds = const nativeapi.Rectangle(
          x: 50,
          y: 50,
          width: 640,
          height: 840,
        )
        ..show();
    }
    final report = <String, dynamic>{
      'schema_version': 1,
      'profile_mode': kProfileMode,
      'fixture_comment_count': _commentCount,
      'limits': {
        'minimum_frames': _minimumFrames,
        'frame_p95_ms': _frameP95LimitMs,
        'frame_max_ms': _frameMaxLimitMs,
        'slow_frame_ms': _slowFrameLimitMs,
        'slow_frame_ratio': _slowFrameRatioLimit,
        'filter_p95_ms': _filterP95LimitMs,
        'recommendation_p95_ms': _recommendationP95LimitMs,
      },
    };
    binding.reportData = report;
    // A debug run can validate the harness, but must never pass the CI gate.
    expect(kProfileMode, isTrue, reason: 'Run flutter drive --profile.');
    expect(
      [
        _frameP95LimitMs,
        _frameMaxLimitMs,
        _filterP95LimitMs,
        _recommendationP95LimitMs,
        _slowFrameRatioLimit,
      ].every((limit) => limit.isFinite && limit > 0),
      isTrue,
    );
    expect(_slowFrameRatioLimit, lessThan(1));

    GStorage.setting = _MemoryBox();
    GStorage.localCache = _MemoryBox();
    await GStorage.setting.put(SettingBoxKey.enableHttp2, false);
    final offlineAdapter = _OfflineAdapter();
    Request();
    Request.dio.interceptors.clear();
    Request.dio.httpClientAdapter = offlineAdapter;
    await Pref.setCommentPlusOneMode(CommentPlusOneMode.allVideos);
    _configureFilters();

    final filterComments = List.generate(
      _commentCount,
      (index) => _comment(index, filtering: true),
      growable: false,
    );
    final expectedRemoved = Iterable.generate(_commentCount)
        .where((index) => index % 5 == 0 || index % 7 == 0 || index % 11 == 0)
        .length;
    int filterBatch() => filterComments.where(ReplyGrpc.needRemoveGrpc).length;
    for (var i = 0; i < 5; i++) {
      expect(filterBatch(), expectedRemoved);
    }
    final filterDurations = <double>[];
    for (var i = 0; i < _filterSamples; i++) {
      final stopwatch = Stopwatch()..start();
      final removed = filterBatch();
      stopwatch.stop();
      filterDurations.add(stopwatch.elapsedMicroseconds / 1000);
      expect(removed, expectedRemoved);
      // Yield between page batches, as the production response path does.
      await Future<void>.delayed(Duration.zero);
    }
    report['comment_filter'] = {
      ..._durationSummary(filterDurations),
      'comments_per_batch': _commentCount,
      'removed_per_batch': expectedRemoved,
      'samples_ms': filterDurations,
    };
    final recommendationDurations = (await measureRecommendationRefresh())
        .map((duration) => duration.inMicroseconds / 1000.0)
        .toList(growable: false);
    report['recommendation_refresh'] = {
      ..._durationSummary(recommendationDurations),
      'pages_per_refresh': 3,
      'items_per_page': 30,
      'visible_items_per_refresh': 15,
      'samples_ms': recommendationDurations,
    };
    final followedUploaderPerformance = await measureFollowedUploaderFilter();
    report['followed_uploader_filter'] = followedUploaderPerformance;
    for (final mode in ['disabled', 'cold', 'warm']) {
      final timings = followedUploaderPerformance[mode] as Map;
      expect(timings['p95_ms'], lessThanOrEqualTo(_filterP95LimitMs));
    }

    final controller = ScrollController();
    addTearDown(controller.dispose);
    final comments = List.generate(_commentCount, _comment, growable: false);
    await tester.binding.setSurfaceSize(const Size(420, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const desktopReplies = bool.fromEnvironment('PERF_DESKTOP_REPLY');
    final list = ListView.builder(
      controller: controller,
      itemCount: comments.length,
      itemBuilder: (context, index) => ReplyItemGrpc(
        key: ValueKey('comment-$index'),
        replyItem: comments[index],
        replyLevel: 1,
        desktopLightbox: desktopReplies,
        upMid: Int64(1001),
        onReply: (_) {},
        onCommentPlusOne: (_) async {},
      ),
    );
    await tester.pumpWidget(
      GetMaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: desktopReplies ? DesktopReplySelection(child: list) : list,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('comment-0')), findsOneWidget);
    expect(
      find.textContaining('Comment 0.', findRichText: true),
      findsWidgets,
    );
    expect(find.byType(ReplyItemGrpc), findsWidgets);
    expect(controller.position.maxScrollExtent, greaterThan(4500));

    // Warm image decoding, font layout, shaders and both scrolling directions.
    await _scroll(tester, controller);
    await Future<void>.delayed(const Duration(seconds: 1));
    final frames = <FrameTiming>[];
    void collectFrames(List<FrameTiming> timings) => frames.addAll(timings);
    SchedulerBinding.instance.addTimingsCallback(collectFrames);
    try {
      binding.measuring = _frameworkOnly;
      await _scroll(tester, controller);
      binding.measuring = false;
      // FrameTiming delivery is batched by the engine. Drain the final batch.
      await Future<void>.delayed(const Duration(seconds: 1));
    } finally {
      SchedulerBinding.instance.removeTimingsCallback(collectFrames);
    }
    if (_frameworkOnly) {
      final drawMs = binding.drawMs;
      report['clock'] = 'framework_draw_frame';
      report['framework_draw_count'] = drawMs.length;
      report['unexpected_requests'] = offlineAdapter.unexpectedRequests;
      expect(drawMs.length, greaterThanOrEqualTo(_minimumFrames));
      report['framework_draw'] = {
        ..._durationSummary(drawMs),
        'samples_ms': drawMs,
      };
      expect(offlineAdapter.unexpectedRequests, isEmpty);
      expect(tester.takeException(), isNull);
      expect(
        _percentile(filterDurations, .95),
        lessThanOrEqualTo(_filterP95LimitMs),
      );
      expect(
        _percentile(recommendationDurations, .95),
        lessThanOrEqualTo(_recommendationP95LimitMs),
      );
      expect(_percentile(drawMs, .95), lessThanOrEqualTo(_frameP95LimitMs));
      expect(drawMs.reduce(math.max), lessThanOrEqualTo(_frameMaxLimitMs));
      await tester.pumpWidget(const SizedBox.shrink());
      report['passed'] = true;
      return;
    }
    report['frame_count'] = frames.length;
    if (frames.isEmpty) {
      report['passed'] = false;
      report['violations'] = ['No rendered frame timings were collected.'];
      fail('No rendered frame timings were collected.');
    }
    final buildMs = [
      for (final frame in frames) frame.buildDuration.inMicroseconds / 1000,
    ];
    final rasterMs = [
      for (final frame in frames) frame.rasterDuration.inMicroseconds / 1000,
    ];
    final totalSpanMs = [
      for (final frame in frames) frame.totalSpan.inMicroseconds / 1000,
    ];
    final workMs = [
      for (var i = 0; i < frames.length; i++) math.max(buildMs[i], rasterMs[i]),
    ];
    final slowFrameRatio =
        workMs.where((duration) => duration > _slowFrameLimitMs).length /
        workMs.length;
    report['comment_scroll'] = {
      'build': _durationSummary(buildMs),
      'raster': _durationSummary(rasterMs),
      'total_span': _durationSummary(totalSpanMs),
      'frame_work': _durationSummary(workMs),
      'over_16_67_ms_ratio':
          workMs.where((duration) => duration > 1000 / 60).length /
          workMs.length,
      'over_50_ms_ratio': slowFrameRatio,
      'build_samples_ms': buildMs,
      'raster_samples_ms': rasterMs,
      'total_span_samples_ms': totalSpanMs,
    };
    report['unexpected_requests'] = offlineAdapter.unexpectedRequests;
    final violations = <String>[
      if (frames.length < _minimumFrames)
        'Expected at least $_minimumFrames rendered frames, got ${frames.length}.',
      if (_percentile(filterDurations, 0.95) > _filterP95LimitMs)
        'Comment filtering p95 exceeds $_filterP95LimitMs ms per 500 comments.',
      if (_percentile(recommendationDurations, 0.95) >
          _recommendationP95LimitMs)
        'Recommendation refresh p95 exceeds $_recommendationP95LimitMs ms.',
      if (_percentile(workMs, 0.95) > _frameP95LimitMs)
        'Scroll frame work p95 exceeds $_frameP95LimitMs ms.',
      if (workMs.reduce(math.max) > _frameMaxLimitMs)
        'A scroll frame exceeds $_frameMaxLimitMs ms.',
      if (slowFrameRatio > _slowFrameRatioLimit)
        'Scroll frames above $_slowFrameLimitMs ms exceed $_slowFrameRatioLimit.',
      if (offlineAdapter.unexpectedRequests.isNotEmpty)
        'Unexpected HTTP requests were made by the offline fixture.',
      if (tester.takeException() != null)
        'The production comment widget raised a Flutter exception.',
    ];
    report['violations'] = violations;
    report['passed'] = violations.isEmpty;
    expect(violations, isEmpty, reason: violations.join('\n'));
    await tester.pumpWidget(const SizedBox.shrink());
  }, timeout: const Timeout(Duration(minutes: 3)));
}
