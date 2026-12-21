import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo, Member, MainListReply, Mode;
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/video/reply/controller.dart';
import 'package:ex_piliplus/pages/video/reply/desktop_reply_filters.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/desktop_reply_toolbar.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Box implements Box<dynamic> {
  final data = <dynamic, dynamic>{};
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => data[key] ?? defaultValue;
  @override
  Future<void> put(dynamic key, dynamic value) async => data[key] = value;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Controller extends VideoReplyController {
  _Controller() : super(heroTag: 'toolbar') {
    openDesktopThread = (_, _) {};
  }
  @override
  int get oid => 100;
  int reloads = 0;
  final offsets = <String?>[];
  LoadingState<MainListReply>? result;
  @override
  Future<LoadingState<MainListReply>> customGetData() async {
    reloads++;
    offsets.add(requestOffset);
    if (result != null) return result!;
    return Success(MainListReply());
  }
}

Widget _app(VideoReplyController controller) => GetMaterialApp(
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: Scaffold(
    body: Center(
      child: SizedBox(
        width: 260,
        child: DesktopReplyToolbar(controller: controller),
      ),
    ),
  ),
);

void main() {
  setUpAll(() {
    GStorage.setting = _Box();
    GStorage.localCache = _Box();
  });

  test(
    'only uploader retains whole threads and counts each hidden root once',
    () {
      final filters = DesktopReplyFilters();
      final author = ReplyInfo(
        id: Int64(1),
        member: Member(mid: Int64(7)),
      )..replies.add(ReplyInfo(mid: Int64(8)));
      final viewer = ReplyInfo(id: Int64(2), mid: Int64(8));
      final source = [author, viewer];
      filters.received.addAll([
        Int64(1),
        Int64(2),
        Int64(3),
        Int64(3),
        Int64.ZERO,
      ]);
      expect(filters.visible(source, Int64(7)), same(source));
      expect(
        filters.hiddenCount(source, Int64(7), hiddenByFollowRule: (_) => false),
        1,
      );
      filters.onlyUploader.value = true;
      final filtered = filters.visible(source, Int64(7))!;
      expect(filtered.single, same(author));
      expect(author.replies.single.mid, Int64(8));
      expect(
        filters.hiddenCount(
          source,
          Int64(7),
          hiddenByFollowRule: (r) => r.id == Int64(2),
        ),
        2,
      );
      expect(filters.visible(source, null), hasLength(2));
      expect(source, hasLength(2));
    },
  );

  testWidgets('filter menu reports loaded roots only and toggles locally', (
    tester,
  ) async {
    final controller = _Controller()..onInit();
    addTearDown(controller.onClose);
    controller.upMid = Int64(7);
    controller.desktopFilters.received.addAll([Int64(1), Int64(2)]);
    controller.loadingState.value = Success([
      ReplyInfo(id: Int64(1), mid: Int64(8)),
    ]);
    await tester.pumpWidget(_app(controller));
    await tester.tap(find.byIcon(Icons.filter_list_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Top-level comments filtered: 1'), findsOneWidget);
    await tester.tap(find.text('Uploader only'));
    await tester.pumpAndSettle();
    expect(controller.desktopFilters.onlyUploader.value, isTrue);
    expect(controller.reloads, 0);
    await tester.tap(find.byIcon(Icons.filter_list_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Top-level comments filtered: 2'), findsOneWidget);
    await tester.tap(find.text('Uploader only'));
    await tester.pumpAndSettle();
    expect(controller.desktopFilters.onlyUploader.value, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sorting and refresh reload the desktop list', (tester) async {
    final controller = _Controller()..onInit();
    addTearDown(controller.onClose);
    controller.sortType.value = .hot;
    controller.loadingState.value = const Success(<ReplyInfo>[]);
    await tester.pumpWidget(_app(controller));
    await tester.tap(find.text('Newest'));
    await tester.pumpAndSettle();
    expect(controller.mode, Mode.MAIN_LIST_TIME);
    expect(controller.reloads, 1);
    await tester.tap(find.byIcon(Icons.refresh_rounded));
    await tester.pumpAndSettle();
    expect(controller.reloads, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('refresh keeps committed rows and cursor until retry succeeds', (
    tester,
  ) async {
    final controller = _Controller()..onInit();
    addTearDown(controller.onClose);
    final rows = [ReplyInfo(id: Int64.ONE)];
    controller.loadingState.value = Success(rows);
    controller
      ..nextOffset = 'cursor'
      ..page = 4;
    controller.desktopFilters.received.add(Int64.ONE);
    controller.result = const ReplyNetworkError('offline');
    await tester.pumpWidget(_app(controller));
    await tester.tap(find.byIcon(Icons.refresh_rounded));
    await tester.pumpAndSettle();
    expect(controller.loadingState.value.data, same(rows));
    expect(controller.page, 4);
    expect(controller.nextOffset, 'cursor');
    expect(controller.desktopFilters.received, contains(Int64.ONE));
    expect(controller.offsets, [null]);
    await controller.onLoadMore();
    expect(controller.reloads, 1);
    controller.result = Success(
      MainListReply(replies: [ReplyInfo(id: Int64(2))]),
    );
    await tester.tap(find.textContaining('offline'));
    await tester.pumpAndSettle();
    expect(controller.offsets, [null, null]);
    expect(controller.networkFailure.value, isNull);
    expect(controller.loadingState.value.data!.single.id, Int64(2));
  });

  test(
    'pagination retry keeps the offset, hard reload never leaks old rows',
    () async {
      final controller = _Controller()..onInit();
      addTearDown(controller.onClose);
      final rows = [ReplyInfo(id: Int64.ONE)];
      controller.loadingState.value = Success(rows);
      controller
        ..nextOffset = 'next'
        ..result = const ReplyNetworkError('offline');
      await controller.onLoadMore();
      await controller.onLoadMore();
      expect(controller.offsets, ['next']);
      expect(controller.loadingState.value.data, same(rows));
      controller.result = Success(
        MainListReply(replies: [ReplyInfo(id: Int64(2))]),
      );
      await controller.retryComments();
      expect(controller.offsets, ['next', 'next']);
      expect(controller.loadingState.value.data, hasLength(2));
      controller.result = const ReplyNetworkError('offline');
      await controller.onReload();
      expect(controller.loadingState.value, isA<ReplyNetworkError>());
      expect(controller.networkFailure.value, isNull);
    },
  );
}
