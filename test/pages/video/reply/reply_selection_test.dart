import 'package:yuri/pages/video/reply/widgets/desktop_reply_selection.dart';
import 'package:yuri/common/widgets/selection_text.dart';
import 'package:yuri/common/widgets/text_more/text_more.dart';
import 'package:yuri/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:yuri/l10n/app_localization_delegates.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/accounts/account.dart';
import 'package:yuri/utils/extension/selectable_region_ext.dart';
import 'package:yuri/utils/storage.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Box<T> implements Box<T> {
  @override
  bool get isNotEmpty => false;
  @override
  T? get(dynamic key, {T? defaultValue}) => defaultValue;
  @override
  Future<void> put(dynamic key, T value) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ReplyInfo _reply(int id, int parent) => ReplyInfo(
  id: Int64(id),
  root: Int64.ONE,
  parent: Int64(parent),
  type: Int64.ONE,
  oid: Int64(888),
  mid: Int64(id),
  member: Member(mid: Int64(id), name: 'Author $id'),
  content: Content(message: 'Body $id long enough for a drag'),
);

Widget _app(ReplyInfo root, {VoidCallback? toggle}) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: DesktopReplySelection(
      child: SingleChildScrollView(
        child: ReplyItemGrpc(
          replyItem: root,
          replyLevel: 1,
          desktopLightbox: true,
          desktopThreadBuilder: (children, _) => Column(children: children),
          replyReply: (_, _) => toggle == null
              ? fail('selection must not toggle the thread')
              : toggle(),
        ),
      ),
    ),
  ),
);

void main() {
  final menu = find.byKey(const ValueKey('desktop-reply-menu'));
  void expectDesktopActions(WidgetTester tester) {
    final tiles = tester.widgetList<ListTile>(
      find.descendant(of: menu, matching: find.byType(ListTile)),
    );
    expect(tiles.map((tile) => (tile.title! as Text).data), [
      'Nano comment score',
      'Report',
      'Copy all',
      'Select and copy',
      'Save comment',
    ]);
    expect(tiles.first.enabled, isFalse);
    expect(tiles.last.enabled, isTrue);
  }

  setUpAll(() {
    GStorage.setting = _Box<dynamic>();
    GStorage.localCache = _Box<dynamic>();
    Accounts.account = _Box<LoginAccount>();
  });

  test(
    'saved thread includes only the visible parent path, even with cycles',
    () {
      final root = _reply(1, 0);
      final parent = _reply(2, 1);
      final child = _reply(3, 2);
      final sibling = _reply(4, 1);
      expect(replyAncestorChain(root, child, [child, sibling, parent]), [
        root,
        parent,
        child,
      ]);
      expect(replyAncestorChain(root, child, [sibling]), [root, child]);
      parent.parent = child.id;
      expect(replyAncestorChain(root, child, [parent, child]), [
        root,
        parent,
        child,
      ]);
    },
  );

  testWidgets('one list selection region covers only comment bodies', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: DesktopReplySelection(
            child: ListView(
              children: [
                for (final id in [1, 2])
                  ReplyItemGrpc(
                    replyItem: _reply(id, 0),
                    replyLevel: 1,
                    desktopLightbox: true,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SelectionArea), findsOneWidget);
    final region = tester.state<SelectableRegionState>(
      find.byType(SelectableRegion),
    )..selectAll();
    await tester.pump();
    expect(region.selectedText, contains('Body 1'));
    expect(region.selectedText, contains('Body 2'));
    expect(region.selectedText, isNot(contains('Author')));
    region.clearSelection();
  });

  testWidgets('mouse drag selects the rendered comment body in place', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_reply(1, 0)));
    await tester.pumpAndSettle();
    final start =
        tester.getTopLeft(find.byType(TextMore)) + const Offset(2, 10);
    final gesture = await tester.startGesture(
      start,
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(60, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(110, 0));
    await gesture.up();
    await tester.pumpAndSettle();
    final region = tester.state<SelectableRegionState>(
      find.byType(SelectableRegion),
    );
    expect(region.selectedText, contains('Body'));
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets(
    'mouse click and secondary click retain the existing reply actions',
    (tester) async {
      var toggles = 0;
      await tester.pumpWidget(_app(_reply(1, 0), toggle: () => toggles++));
      await tester.pumpAndSettle();
      final point =
          tester.getTopLeft(find.byType(TextMore)) + const Offset(12, 10);
      await tester.tapAt(point, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(toggles, 1);
      await tester.tapAt(
        point,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      expect(find.byType(SelectionText), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
      expect(menu, findsOneWidget);
      expectDesktopActions(tester);
      expect(tester.getTopLeft(menu), point);
      await tester.tapAt(const Offset(790, 590));
      await tester.pumpAndSettle();
      expect(menu, findsNothing);
      expect(toggles, 1);
    },
  );

  testWidgets(
    'long press highlights the complete desktop comment until dismissal',
    (tester) async {
      final root = _reply(1, 0)..count = Int64.ONE;
      root.replies.add(_reply(2, 1));
      await tester.pumpWidget(_app(root));
      await tester.pumpAndSettle();
      final preview = find.textContaining('Body 2', findRichText: true).first;
      final bounds = tester.getRect(preview);
      final author = tester.getRect(find.text('Author 1'));
      final foreground = find.ancestor(
        of: preview,
        matching: find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              w.position == DecorationPosition.foreground &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).color != null,
        ),
      );
      expect(foreground, findsNothing);
      await tester.longPress(find.byType(TextMore));
      await tester.pump();
      expect(menu, findsOneWidget);
      expect(
        find.ancestor(of: menu, matching: find.byType(ScaleTransition)),
        findsWidgets,
      );
      expect(
        find.ancestor(of: menu, matching: find.byType(FadeTransition)),
        findsNothing,
      );
      await tester.pumpAndSettle();
      expect(foreground, findsOneWidget);
      final highlight = tester.getRect(foreground);
      expect(highlight.left, 0);
      expect(highlight.top, lessThan(author.top));
      expect(highlight.bottom, greaterThan(bounds.bottom));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(foreground, findsNothing);
    },
  );

  testWidgets('desktop popup avoids bottom and right window edges', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomRight,
            child: SizedBox(
              width: 300,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ReplyItemGrpc(
                    replyItem: _reply(1, 0),
                    replyLevel: 1,
                    desktopLightbox: true,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final point =
        tester.getBottomRight(find.byType(TextMore)) - const Offset(5, 5);
    await tester.tapAt(
      point,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    final rect = tester.getRect(menu);
    expect(rect.bottom, lessThanOrEqualTo(592));
    expect(rect.right, lessThanOrEqualTo(792));
    expect(rect.width, lessThanOrEqualTo(248));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(menu, findsNothing);
  });

  for (final nested in [false, true]) {
    testWidgets(
      'long press shows compact actions without a duplicate body (nested: $nested)',
      (tester) async {
        final root = _reply(1, 0);
        final child = _reply(2, 1);
        if (nested) {
          root.count = Int64.ONE;
          root.replies.add(child);
        }
        await tester.pumpWidget(_app(root));
        await tester.pumpAndSettle();
        await tester.longPress(
          nested
              ? find.textContaining('Body 2', findRichText: true).first
              : find.byType(TextMore),
        );
        await tester.pumpAndSettle();
        expect(menu, findsOneWidget);
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.byType(SelectionText), findsNothing);
        expect(find.byIcon(Icons.copy_outlined), findsOneWidget);
        await tester.tap(find.byIcon(Icons.copy_outlined));
        await tester.pumpAndSettle();
        final body = tester.widget<SelectionText>(find.byType(SelectionText));
        expect(
          body.textSpan!.toPlainText(),
          (nested ? child : root).content.message,
        );
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        await tester.longPress(
          nested
              ? find.textContaining('Body 2', findRichText: true).first
              : find.byType(TextMore),
        );
        await tester.pumpAndSettle();
        expectDesktopActions(tester);
      },
    );
  }
}
