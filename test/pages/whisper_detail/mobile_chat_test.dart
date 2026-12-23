import 'package:ex_piliplus/grpc/bilibili/im/type.pb.dart' show Msg;
import 'package:ex_piliplus/l10n/app_localization_delegates.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/whisper_detail/widget/mobile_chat.dart';
import 'package:ex_piliplus/utils/feed_back.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Msg _message(int sender, int seconds, {int type = 1}) => Msg(
  senderUid: Int64(sender),
  msgType: type,
  timestamp: Int64(
    DateTime(2026, 6, 12, 12).millisecondsSinceEpoch ~/ 1000 + seconds,
  ),
);

void main() {
  test('Messages group only for the same sender within five minutes', () {
    final base = _message(10, 0);
    expect(sameChatGroup(base, _message(10, 299)), isTrue);
    expect(sameChatGroup(base, _message(10, 300)), isFalse);
    expect(sameChatGroup(base, _message(11, 15)), isFalse);
    expect(sameChatGroup(base, _message(10, 20, type: 18)), isFalse);
    expect(chatTimeBreak(base, null), isTrue);
  });

  Widget app(Widget body) => MaterialApp(
    locale: const Locale('en'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: appLocalizationsDelegates,
    home: Scaffold(body: SizedBox(width: 300, child: body)),
  );
  const avatar = Icon(Icons.person);

  testWidgets(
    'Only last incoming bubble has an avatar. Own text aligns right.',
    (tester) async {
      final a = _message(10, 1);
      final b = _message(10, 2);
      final own = _message(11, 3);
      await tester.pumpWidget(
        app(
          Column(
            children: [
              MobileChatBubble(
                message: a,
                newer: b,
                owner: false,
                avatar: avatar,
                onAction: null,
                child: const Text('one'),
              ),
              MobileChatBubble(
                message: b,
                newer: own,
                older: a,
                owner: false,
                avatar: avatar,
                onAction: null,
                child: const Text('two'),
              ),
              MobileChatBubble(
                message: own,
                older: b,
                owner: true,
                avatar: avatar,
                onAction: null,
                child: const Text('mine'),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.person), findsOneWidget);
      expect(
        tester.getCenter(find.text('mine')).dx,
        greaterThan(tester.getCenter(find.text('two')).dx),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Long press lifts text and shows actions without performing them',
    (tester) async {
      enableFeedback = false;
      var performed = false;
      await tester.pumpWidget(
        app(
          MobileChatBubble(
            message: _message(1, 0),
            owner: true,
            avatar: avatar,
            onAction: () => performed = true,
            text: 'text',
            child: const Text('text'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.longPress(find.text('text'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.copy_rounded), findsOneWidget);
      expect(find.byIcon(Icons.undo_rounded), findsOneWidget);
      expect(find.byIcon(Icons.flag_outlined), findsNothing);
      expect(performed, isFalse);
      expect(tester.takeException(), isNull);
    },
  );
}
