import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:ex_piliplus/common/widgets/text_ellipsis/text_ellipsis.dart';

import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/desktop_author_hover_card.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/desktop_reply_thread.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/zan_grpc.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Box implements Box<dynamic> {
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => defaultValue;
  @override
  Future<void> put(dynamic key, dynamic value) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ReplyInfo _reply(int id, {List<ReplyInfo> preview = const []}) => ReplyInfo(
  id: Int64(id),
  root: Int64.ONE,
  parent: Int64.ONE,
  type: Int64.ONE,
  oid: Int64(888),
  mid: Int64(id),
  member: Member(mid: Int64(id), name: 'User $id'),
  content: Content(message: 'Comment $id'),
  replyControl: ReplyControl(upLike: id == 1, location: 'Location'),
  count: id == 1 ? Int64(6) : Int64.ZERO,
  replies: preview,
);

Widget _app(
  ReplyInfo root,
  Future<DesktopThreadPage> Function(ReplyInfo, String?, FoldCard?) fetch, {
  void Function(ReplyInfo, ReplyInfo, ValueChanged<ReplyInfo?>)? respond,
  ValueChanged<ReplyInfo?>? publish,
  double scale = 1,
  bool reduced = false,
  bool mobile = false,
}) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: reduced,
        ),
        child: SizedBox(
          width: 280,
          child: SingleChildScrollView(
            child: DesktopReplyThread(
              mobile: mobile,
              root: root,
              upMid: Int64.ONE,
              heroTag: 'demo',
              onRespond: respond ?? (_, _, _) {},
              onPublished: publish ?? (_) {},
              onRemove: (_) {},
              onOpenDetail: (_, _) => fail('normal expansion must stay inline'),
              onToggleTop: (_) {},
              onCheckReply: (_) {},
              onCommentPlusOne: (_) async {},
              fetch: fetch,
            ),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  setUpAll(() {
    GStorage.setting = _Box();
    GStorage.localCache = _Box();
  });
  tearDown(() => ReplyGrpc.replyUsernameFilterList = '');

  testWidgets('mobile expands inline and targets individual replies', (
    tester,
  ) async {
    final child = _reply(2);
    final root = _reply(1, preview: [child]);
    ReplyInfo? target;
    await tester.pumpWidget(
      _app(
        root,
        (_, _, _) async =>
            (replies: [child, _reply(3)], next: null, fold: null),
        mobile: true,
        respond: (_, reply, _) => target = reply,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextEllipsis).last);
    expect(target, same(child));
    await tester.tap(find.text('全部 6 条回复'));
    await tester.pumpAndSettle();
    expect(find.byType(ZanButtonGrpc), findsNWidgets(3));
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down).last);
    await tester.pumpAndSettle();
    expect(find.byType(ZanButtonGrpc), findsOneWidget);
  });

  test('reply surface follows light, tinted dark and pure black themes', () {
    for (final background in [
      Colors.white,
      const Color(0xff211b1d),
      Colors.black,
    ]) {
      final colors = background == Colors.white
          ? ColorScheme.light(surface: background)
          : ColorScheme.dark(surface: background);
      final surface = desktopReplySurface(colors);
      final difference =
          surface.computeLuminance() - background.computeLuminance();
      expect(
        difference,
        background == Colors.black ? greaterThan(0) : lessThan(0),
      );
      expect(difference.abs(), lessThan(.1));
    }
  });

  testWidgets(
    'shows two compact previews with inline metadata and a centered footer',
    (tester) async {
      final example = _reply(2)
        ..ctime = Int64(DateTime(2023, 7, 12).millisecondsSinceEpoch ~/ 1000);
      final root = _reply(1, preview: [example, _reply(3), _reply(4)]);
      await tester.pumpWidget(
        _app(root, (_, _, _) async => throw StateError('unexpected request')),
      );
      await tester.pumpAndSettle();
      final surface = find.byKey(const ValueKey('desktop-reply-surface'));
      final previews = find.descendant(
        of: surface,
        matching: find.byType(TextEllipsis),
      );
      expect(previews, findsNWidgets(2));
      final first = tester.widget<TextEllipsis>(previews.first);
      expect(first.maxLines, 2);
      expect(
        first.textSpan!.toPlainText(),
        contains('User 2: Comment 2  2023-07-12 · Location'),
      );
      final paper = tester.widget<Material>(surface);
      expect(paper.elevation, 0);
      expect(paper.borderRadius, BorderRadius.circular(10));
      final footer = find.descendant(
        of: surface,
        matching: find.byType(TextButton),
      );
      expect(
        tester.getCenter(footer).dx,
        closeTo(tester.getCenter(surface).dx, .5),
      );
      expect(
        tester.getTopLeft(footer).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(previews.last).dy),
      );
    },
  );

  testWidgets('all replies fit the preview without a redundant footer', (
    tester,
  ) async {
    final child = _reply(2);
    final root = _reply(1, preview: [child])..count = Int64.ONE;
    await tester.pumpWidget(
      _app(root, (_, _, _) async => (replies: [child], next: null, fold: null)),
    );
    await tester.pumpAndSettle();
    final surface = find.byKey(const ValueKey('desktop-reply-surface'));
    expect(find.text('全部 1 条回复'), findsNothing);
    final previewInk = find
        .descendant(of: surface, matching: find.byType(InkWell))
        .first;
    await tester.tapAt(tester.getTopRight(previewInk) + const Offset(-3, 3));
    await tester.pumpAndSettle();
    expect(find.text('收起回复'), findsOneWidget);
    expect(find.text('User 2'), findsOneWidget);
  });

  testWidgets(
    'inline previews expand, deduplicate pages and collapse without navigation',
    (tester) async {
      final offsets = <String?>[];
      await tester.pumpWidget(
        _app(_reply(1, preview: [_reply(2)]), (_, offset, _) async {
          offsets.add(offset);
          return (
            replies: [_reply(3), if (offset != null) _reply(4)],
            next: 'p2',
            fold: null,
          );
        }),
      );
      await tester.pumpAndSettle();
      expect(find.byType(DesktopAuthorHoverCard), findsOneWidget);
      expect(find.text('UP主觉得很赞'), findsOneWidget);
      expect(offsets, isEmpty);
      await tester.tap(find.text('全部 6 条回复'));
      await tester.pumpAndSettle();
      expect(find.byType(ZanButtonGrpc), findsNWidgets(2));
      expect(find.text('收起回复'), findsNothing);
      await tester.tap(find.text('加载更多回复'));
      await tester.pumpAndSettle();
      expect(offsets, [null, 'p2']);
      expect(find.byType(ZanButtonGrpc), findsNWidgets(3));
      expect(find.text('加载更多回复'), findsNothing);
      await tester.tap(find.text('收起回复'));
      await tester.pumpAndSettle();
      expect(find.byType(ZanButtonGrpc), findsOneWidget);
      await tester.tap(find.text('全部 6 条回复'));
      await tester.pumpAndSettle();
      expect(offsets.length, 2);
      expect(find.byType(ZanButtonGrpc), findsNWidgets(3));
    },
  );

  testWidgets('retries, preserves reply target and excludes hidden authors', (
    tester,
  ) async {
    var calls = 0;
    var sent = 0;
    ReplyGrpc.replyUsernameFilterList = 'User 4';
    await tester.pumpWidget(
      _app(
        _reply(1),
        (_, _, _) async {
          if (calls++ == 0) throw Exception('offline');
          return (replies: [_reply(3), _reply(4)], next: null, fold: null);
        },
        respond: (root, target, publish) {
          expect(root.id, Int64.ONE);
          expect(target.id, Int64(3));
          publish(_reply(5));
        },
        publish: (_) => sent++,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('全部 6 条回复'));
    await tester.pumpAndSettle();
    expect(find.text('收起回复'), findsNothing);
    await tester.tap(find.text('点击重试'));
    await tester.pumpAndSettle();
    expect(find.text('User 4'), findsNothing);
    expect(find.text('User 3'), findsOneWidget);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer();
    await mouse.moveTo(tester.getCenter(find.text('User 3')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('回复').last);
    await tester.pumpAndSettle();
    expect(sent, 1);
    expect(find.text('User 5'), findsOneWidget);
  });

  testWidgets('stale single reply cannot leave a misleading empty thread', (
    tester,
  ) async {
    final root = _reply(1)..count = Int64.ONE;
    await tester.pumpWidget(
      _app(
        root,
        (_, _, _) async => (replies: <ReplyInfo>[], next: null, fold: null),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('全部 1 条回复'), findsNothing);
    await tester.tap(find.text('查看全部'));
    await tester.pumpAndSettle();
    expect(root.count, Int64.ZERO);
    expect(find.text('暂无回复'), findsNothing);
    expect(find.byKey(const ValueKey('desktop-reply-surface')), findsNothing);
  });

  testWidgets('empty filtered page still loads next and fixes stale previews', (
    tester,
  ) async {
    final root = _reply(1, preview: [_reply(2)]);
    await tester.pumpWidget(
      _app(
        root,
        (_, offset, _) async => (
          replies: [if (offset != null) _reply(3)],
          next: offset == null ? 'next' : null,
          fold: null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('全部 6 条回复'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('加载更多回复'));
    await tester.pumpAndSettle();
    expect(find.text('User 3'), findsOneWidget);
    await tester.tap(find.text('收起回复'));
    await tester.pumpAndSettle();
    expect(root.count, Int64.ONE);
    expect(root.replies.single.id, Int64(3));
    expect(find.text('全部 6 条回复'), findsNothing);
  });

  testWidgets('a late page cannot reappear on another root', (tester) async {
    final pending = Completer<DesktopThreadPage>();
    await tester.pumpWidget(_app(_reply(1), (_, _, _) => pending.future));
    await tester.pumpAndSettle();
    await tester.tap(find.text('全部 6 条回复'));
    await tester.pump();
    await tester.pumpWidget(_app(_reply(9), (_, _, _) => pending.future));
    pending.complete((replies: [_reply(3)], next: null, fold: null));
    await tester.pumpAndSettle();
    expect(find.text('User 3'), findsNothing);
    expect(find.text('User 9'), findsOneWidget);
  });

  testWidgets('narrow sidebar wraps actions at large font size', (
    tester,
  ) async {
    final root = _reply(1);
    root.member.name = 'A very long uploader name';
    root.member.level = Int64(6);
    root.like = Int64(100000000);
    await tester.pumpWidget(
      _app(
        root,
        (_, _, _) async => (replies: [_reply(3)], next: null, fold: null),
        scale: 1.5,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('全部 6 条回复'));
    await tester.pumpAndSettle();
    expect(find.text('User 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'slow loading keeps the preview, then resizes from its top edge',
    (tester) async {
      final page = Completer<DesktopThreadPage>();
      await tester.pumpWidget(
        _app(
          _reply(1, preview: [_reply(2), _reply(3)]),
          (_, _, _) => page.future,
        ),
      );
      await tester.pumpAndSettle();
      final surface = find.byKey(const ValueKey('desktop-reply-surface'));
      final compact = tester.getRect(surface);
      await tester.tap(find.text('全部 6 条回复'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('收起回复'), findsNothing);
      expect(tester.getRect(surface), compact);
      expect(
        find.byKey(const ValueKey('desktop-reply-preview')),
        findsOneWidget,
      );
      page.complete((
        replies: [_reply(2), _reply(3), _reply(4)],
        next: null,
        fold: null,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final middle = tester.getRect(surface);
      await tester.pumpAndSettle();
      final expanded = tester.getRect(surface);
      expect(middle.top, compact.top);
      expect(middle.height, greaterThan(compact.height));
      expect(middle.height, lessThan(expanded.height));
      await tester.tap(find.text('收起回复'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        tester.getSize(surface).height,
        inExclusiveRange(compact.height, expanded.height),
      );
      await tester.pumpAndSettle();
      expect(find.text('收起回复'), findsNothing);
      expect(tester.getRect(surface), compact);
    },
  );

  testWidgets(
    'reduced motion switches threads immediately and does not animate height',
    (tester) async {
      await tester.pumpWidget(
        _app(
          _reply(1, preview: [_reply(2)]),
          (_, _, _) async =>
              (replies: [_reply(2), _reply(3)], next: null, fold: null),
          reduced: true,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('全部 6 条回复'));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('desktop-reply-preview')), findsNothing);
      final surface = find.byKey(const ValueKey('desktop-reply-surface'));
      final height = tester.getSize(surface).height;
      await tester.pumpAndSettle();
      expect(tester.getSize(surface).height, height);
    },
  );
}
