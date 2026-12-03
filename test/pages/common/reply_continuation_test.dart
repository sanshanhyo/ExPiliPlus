import 'dart:async';

import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:ex_piliplus/grpc/bilibili/pagination.pb.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/common/reply/fold/reply_fold_mixin.dart';
import 'package:ex_piliplus/pages/common/reply/reply_controller.dart';
import 'package:ex_piliplus/pages/common/reply/reply_footer_mixin.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryBox implements Box<dynamic> {
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => defaultValue;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Controller extends ReplyController<MainListReply>
    with BaseReplyFoldMixin<MainListReply>, ReplyFoldMixin {
  final requestedOffsets = <String?>[];
  final requests = <Completer<LoadingState<MainListReply>>>[];

  @override
  int get oid => 1;

  @override
  int get replyType => 1;

  @override
  int get sourceId => 1;

  @override
  Future<LoadingState<MainListReply>> customGetData() {
    requestedOffsets.add(nextOffset);
    final request = Completer<LoadingState<MainListReply>>();
    requests.add(request);
    return request.future;
  }
}

MainListReply _page({String next = '', bool isEnd = false, int? id}) =>
    MainListReply(
      replies: id == null ? [] : [ReplyInfo(id: Int64(id))],
      cursor: CursorReply(isEnd: isEnd),
      paginationReply: FeedPaginationReply(nextOffset: next),
      subjectControl: SubjectControl(count: Int64(100)),
    );

class _ReplyBody extends StatefulWidget {
  const _ReplyBody(this.controller);

  final _Controller controller;

  @override
  State<_ReplyBody> createState() => _ReplyBodyState();
}

class _ReplyBodyState extends State<_ReplyBody>
    with ReplyFooterMixin<_ReplyBody, MainListReply> {
  @override
  _Controller get controller => widget.controller;

  @override
  ColorScheme get colorScheme => ColorScheme.of(context);

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      Obx(() {
        final rows = controller.loadingState.value.dataOrNull;
        return rows == null || rows.isEmpty
            ? emptyWidget()
            : SliverToBoxAdapter(child: buildFooter());
      }),
    ],
  );
}

Widget _app(_Controller controller) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: _ReplyBody(controller)),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    GStorage.setting = _MemoryBox();
    GStorage.localCache = _MemoryBox();
  });

  test(
    'hidden first batch pauses automatic loading and keeps its cursor',
    () async {
      final controller = _Controller();
      addTearDown(controller.onClose);
      final refresh = controller.onRefresh();
      controller.requests[0].complete(Success(_page(next: 'after-hidden')));
      await refresh;

      expect(controller.loadMorePaused, isTrue);
      expect(controller.isEnd, isFalse);
      expect(controller.nextOffset, 'after-hidden');
      await controller.onLoadMore();
      expect(controller.requests, hasLength(1));

      final continuation = controller.loadNextCommentsPage();
      controller.requests[1].complete(
        Success(_page(next: 'after-visible', id: 7)),
      );
      await continuation;
      expect(controller.requestedOffsets, [null, 'after-hidden']);
      expect(controller.loadingState.value.data!.single.id, Int64(7));
      expect(controller.loadMorePaused, isFalse);
    },
  );

  test('empty appended batch preserves rows and manual refresh restarts at first page', () async {
    final controller = _Controller();
    addTearDown(controller.onClose);
    final refresh = controller.onRefresh();
    controller.requests[0].complete(Success(_page(next: 'page-2', id: 1)));
    await refresh;
    final more = controller.onLoadMore();
    controller.requests[1].complete(Success(_page(next: 'page-5')));
    await more;

    expect(controller.loadingState.value.data!.single.id, Int64(1));
    expect(controller.loadMorePaused, isTrue);
    await controller.onLoadMore();
    expect(controller.requests, hasLength(2));
    final reload = controller.onReload();
    expect(controller.loadMorePaused, isFalse);
    expect(controller.requestedOffsets, [null, 'page-2', null]);
    controller.requests[2].complete(Success(_page(id: 2, isEnd: true)));
    await reload;
    expect(controller.loadingState.value.data!.single.id, Int64(2));
    expect(controller.isEnd, isTrue);
  });

  test(
    'obsolete empty batch cannot pause or change a newer refresh cursor',
    () async {
      final controller = _Controller();
      addTearDown(controller.onClose);
      final old = controller.onRefresh();
      final newest = controller.onRefresh();
      controller.requests[1].complete(Success(_page(next: 'new-page', id: 2)));
      await newest;
      controller.requests[0].complete(Success(_page(next: 'stale-page')));
      await old;
      expect(controller.nextOffset, 'new-page');
      expect(controller.loadMorePaused, isFalse);
      expect(controller.loadingState.value.data!.single.id, Int64(2));
    },
  );

  test('terminal empty batch ends without offering another page', () async {
    final controller = _Controller();
    addTearDown(controller.onClose);
    final refresh = controller.onRefresh();
    controller.requests.single.complete(Success(_page(isEnd: true)));
    await refresh;
    expect(controller.loadMorePaused, isFalse);
    expect(controller.isEnd, isTrue);
    await controller.onLoadMore();
    expect(controller.requests, hasLength(1));
  });

  for (final hasExistingRows in [false, true]) {
    testWidgets(
      'hidden ${hasExistingRows ? 'appended' : 'first'} batch exposes one manual continuation',
      (tester) async {
        final controller = _Controller();
        addTearDown(controller.onClose);
        final initial = controller.onRefresh();
        controller.requests[0].complete(
          Success(_page(next: 'next-page', id: hasExistingRows ? 1 : null)),
        );
        await initial;
        if (hasExistingRows) {
          final more = controller.onLoadMore();
          controller.requests[1].complete(Success(_page(next: 'after-hidden')));
          await more;
        }
        controller.foldCard = FoldCard(bottomText: 'Show folded comments');
        final requestCount = controller.requests.length;
        await tester.pumpWidget(_app(controller));
        await tester.pumpAndSettle();
        expect(find.text('Load next comments page'), findsOneWidget);
        expect(find.text('Show folded comments'), findsOneWidget);
        expect(controller.requests, hasLength(requestCount));

        await tester.tap(find.text('Load next comments page'));
        await tester.pump();
        expect(controller.requests, hasLength(requestCount + 1));
        expect(
          controller.requestedOffsets.last,
          hasExistingRows ? 'after-hidden' : 'next-page',
        );
        controller.requests.last.complete(Success(_page(id: 9, isEnd: true)));
        await tester.pumpAndSettle();
        expect(find.text('Load next comments page'), findsNothing);
        expect(controller.isEnd, isTrue);
        expect(controller.loadMorePaused, isFalse);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
