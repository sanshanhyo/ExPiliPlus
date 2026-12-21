import 'dart:collection';

import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/common/reply/desktop_reply_section.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/desktop_reply_layout.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/zan_grpc.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Replies extends ListBase<ReplyInfo> {
  final items = List.generate(5000, (_) => ReplyInfo());
  int reads = 0;

  @override
  int get length => items.length;

  @override
  set length(int value) => throw UnsupportedError('fixed');

  @override
  ReplyInfo operator [](int index) {
    reads++;
    return items[index];
  }

  @override
  void operator []=(int index, ReplyInfo value) => items[index] = value;
}

void main() {
  test('appending and reordering preserve identity without repeated scans', () {
    final replies = _Replies();
    final keys = [
      for (var i = 4980; i < 5000; i++) DesktopReplyKey(replies.items[i], i),
    ];
    final lookup = DesktopReplyKey.lookup(replies, hasVote: true);
    for (final key in keys) {
      expect(lookup(key), key.index + 1);
    }
    expect(replies.reads, keys.length);

    replies.items.insert(0, ReplyInfo());
    replies.items.removeLast();
    replies.reads = 0;
    final shifted = DesktopReplyKey.lookup(replies, hasVote: false);
    for (final key in keys.take(19)) {
      expect(shifted(key), key.index + 1);
    }
    expect(shifted(keys.last), isNull);
    expect(replies.reads, lessThanOrEqualTo(replies.length + keys.length));
    expect(keys.first, DesktopReplyKey(replies.items[4981], 4981));
  });

  testWidgets('hover and scrolling only update reply actions', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            controller: controller,
            child: Column(
              children: [
                DesktopReplyLayout(
                  reply: ReplyInfo(member: Member(name: 'Member')),
                  nested: false,
                  isOwner: false,
                  divider: false,
                  onAuthor: () {},
                  onMore: () {},
                  onRespond: () {},
                  content: const SizedBox(height: 250),
                ),
                const SizedBox(height: 1000),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final like = tester.widget(find.byType(ZanButtonGrpc));
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(location: const Offset(160, 490));
    addTearDown(pointer.removePointer);
    await pointer.moveTo(const Offset(160, 110));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Reply'), findsOneWidget);
    expect(tester.widget(find.byType(ZanButtonGrpc)), same(like));

    final movement = controller.animateTo(
      50,
      duration: const Duration(milliseconds: 300),
      curve: Curves.linear,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byTooltip('Reply'), findsNothing);
    await tester.pumpAndSettle();
    await movement;
    expect(find.byTooltip('Reply'), findsOneWidget);
    expect(tester.widget(find.byType(ZanButtonGrpc)), same(like));
  });
}
