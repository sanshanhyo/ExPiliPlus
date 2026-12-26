import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models_new/live/live_danmaku/danmaku_msg.dart';
import 'package:ex_piliplus/models_new/live/live_superchat/item.dart';
import 'package:ex_piliplus/models_new/live/live_superchat/user_info.dart';
import 'package:ex_piliplus/pages/danmaku/danmaku_model.dart';
import 'package:ex_piliplus/pages/live_room/controller.dart';
import 'package:ex_piliplus/pages/live_room/superchat/superchat_card.dart';
import 'package:ex_piliplus/pages/live_room/widgets/chat_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget fixture(Widget child) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(1.55)),
      child: SizedBox(width: 255, child: ListView(children: [child])),
    ),
  ),
);

void main() {
  testWidgets('Fast chats are coalesced and pending work is cancellable', (
    tester,
  ) async {
    var flushes = 0;
    final batch = LiveChatBatch(() => flushes++);
    for (var i = 0; i < 500; i++) {
      batch.schedule();
    }
    await tester.pump(const Duration(milliseconds: 99));
    expect(flushes, 0);
    await tester.pump(const Duration(milliseconds: 1));
    expect(flushes, 1);
    batch
      ..schedule()
      ..cancel();
    await tester.pump(const Duration(seconds: 1));
    expect(flushes, 1);
  });

  testWidgets(
    'Message body long press opens the author menu without a bubble',
    (tester) async {
      var menus = 0;
      await tester.pumpWidget(
        fixture(
          MobileLiveMessage(
            message: const DanmakuMsg(
              name: 'A sender',
              text: 'A plain chat message with emoji 🐾',
              emots: {},
              extra: LiveDanmaku(id: 1, mid: 2, dmType: 1, ts: 0, ct: 0),
            ),
            host: true,
            overlay: false,
            onMenu: (_) => menus++,
          ),
        ),
      );
      expect(
        find.textContaining('A plain chat message', findRichText: true),
        findsWidgets,
      );
      await tester.longPress(find.byType(MobileLiveMessage));
      expect(menus, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('New message counter jumps on tap', (tester) async {
    var jumped = false;
    await tester.pumpWidget(
      fixture(MobileChatJump(count: 42, onTap: () => jumped = true)),
    );
    expect(find.textContaining('42'), findsOneWidget);
    await tester.tap(find.byType(MobileChatJump));
    expect(jumped, isTrue);
  });

  testWidgets(
    'Narrow Super Chat keeps the message readable and sender actionable',
    (tester) async {
      var menus = 0;
      await tester.pumpWidget(
        fixture(
          MobileSuperChatSurface(
            item: SuperChatItem(
              id: 1,
              uid: 2,
              price: 180,
              backgroundColor: '#eeeeee',
              backgroundBottomColor: '#da2222',
              backgroundPriceColor: '#aa0033',
              messageFontColor: '#ffffff',
              startSime: 1700000000,
              endTime: 1700000090,
              message: 'Test message content',
              token: '',
              ts: 1700000000,
              roomid: 3,
              userInfo: UserInfo(
                face: '',
                faceFrame: null,
                uname: 'A very long username',
                nameColor: '#ffffff',
              ),
            ),
            avatar: const Icon(Icons.person),
            onMenu: (_) => menus++,
          ),
        ),
      );
      expect(
        find.textContaining('Test message content', findRichText: true),
        findsWidgets,
      );
      await tester.tap(find.text('A very long username'));
      expect(menus, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
