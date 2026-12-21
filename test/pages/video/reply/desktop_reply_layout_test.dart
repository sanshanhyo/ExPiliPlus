import 'package:ex_piliplus/common/widgets/text_more/text_more.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/desktop_author_hover_card.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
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

ReplyInfo _comment(int id) => ReplyInfo(
  id: Int64(id),
  root: Int64.ONE,
  parent: Int64.ONE,
  type: Int64.ONE,
  oid: Int64(888),
  mid: Int64(id),
  member: Member(mid: Int64(id), name: 'Author $id', level: Int64(6)),
  content: Content(message: 'Body $id'),
  replyControl: ReplyControl(
    location: 'Kyoto',
    upLike: id == 1,
    chargedDesc: id == 1 ? 'Supporter' : '',
  ),
  like: Int64(711),
  count: Int64(3),
);

Widget _app({
  ValueChanged<ReplyInfo>? onReply,
  ReplyInfo? comment,
  VoidCallback? onOpenThread,
  bool compact = true,
  double scale = 1,
  bool nested = false,
  double width = 360,
}) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: SizedBox(
          width: width,
          child: SingleChildScrollView(
            child: ReplyItemGrpc(
              replyItem: comment ?? _comment(nested ? 2 : 1),
              replyReply: onOpenThread == null
                  ? null
                  : (_, _) => onOpenThread(),
              desktopLightbox: compact,
              replyLevel: nested ? 2 : 1,
              upMid: Int64(nested ? 2 : 1),
              onReply: onReply ?? (_) {},
              desktopThreadBuilder: nested
                  ? null
                  : (_, _) => const Text('thread'),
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

  for (final compact in [true, false]) {
    testWidgets(
      'long reply expands in place without opening the thread (compact: $compact)',
      (tester) async {
        var opened = 0;
        final previous = ReplyItemGrpc.replyLengthLimit;
        addTearDown(() => ReplyItemGrpc.replyLengthLimit = previous);
        ReplyItemGrpc.replyLengthLimit = 2;
        Widget page(int id) => _app(
          compact: compact,
          onOpenThread: () => opened++,
          comment: _comment(id)
            ..count = Int64.ZERO
            ..content.message = 'i\ni\ni\ni\ni',
        );
        await tester.pumpWidget(page(1));
        await tester.pumpAndSettle();
        final body = find.byType(TextMore);
        final before = tester.getRect(body);
        await tester.tapAt(before.bottomLeft + const Offset(40, -8));
        await tester.pumpAndSettle();
        expect(opened, 0);
        expect(tester.widget<TextMore>(body).maxLines, isNull);
        expect(tester.getSize(body).height, greaterThan(before.height));
        await tester.pumpWidget(page(1));
        expect(tester.widget<TextMore>(body).maxLines, isNull);
        await tester.pumpWidget(page(2));
        expect(tester.widget<TextMore>(body).maxLines, 2);
      },
    );
  }

  testWidgets(
    'header keeps the like count, aligned metadata, text, and thread',
    (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      final name = tester.getRect(find.text('Author 1'));
      final meta = tester.getRect(find.textContaining('Kyoto'));
      final like = tester.getRect(find.text('711'));
      final content = tester.getRect(find.byType(TextMore));
      expect(tester.getSize(find.byType(DesktopAuthorHoverCard)).width, 35);
      expect(meta.left, closeTo(name.left, .1));
      expect(meta.top, greaterThanOrEqualTo(name.bottom));
      expect(content.left, closeTo(name.left, .1));
      expect(tester.getTopLeft(find.text('thread')).dx, closeTo(name.left, .1));
      expect(like.left, greaterThan(name.right));
      expect(like.top, lessThan(meta.top));
      expect(find.text('Liked by creator'), findsOneWidget);
      expect(find.text('Supporter'), findsOneWidget);
      expect(find.byTooltip('Reply'), findsNothing);
      expect(find.byIcon(Icons.more_horiz_rounded), findsNothing);
    },
  );

  testWidgets(
    'hover reveals inline controls without moving text; reply targets the correct author',
    (tester) async {
      ReplyInfo? target;
      await tester.pumpWidget(_app(onReply: (value) => target = value));
      await tester.pumpAndSettle();
      final before = tester.getRect(find.byType(TextMore));
      final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await pointer.addPointer(location: const Offset(600, 400));
      addTearDown(pointer.removePointer);
      await pointer.moveTo(before.center);
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(TextMore)), before);
      expect(find.byIcon(Icons.more_horiz_rounded), findsOneWidget);
      expect(find.byIcon(Icons.thumb_down_outlined), findsOneWidget);
      await tester.tap(find.byTooltip('Reply'));
      await tester.pumpAndSettle();
      expect(target?.id, Int64.ONE);
    },
  );

  testWidgets(
    'focused expanded child supports keyboard reply at large text size',
    (tester) async {
      ReplyInfo? target;
      await tester.pumpWidget(
        _app(
          nested: true,
          width: 186,
          scale: 1.6,
          onReply: (value) => target = value,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(DesktopAuthorHoverCard)).width, 26);
      expect(find.byTooltip('Reply'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Reply'), findsOneWidget);
      final element = tester.element(find.byIcon(Icons.reply_rounded));
      Focus.of(element).requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(target?.id, Int64(2));
      expect(tester.takeException(), isNull);
    },
  );
}
