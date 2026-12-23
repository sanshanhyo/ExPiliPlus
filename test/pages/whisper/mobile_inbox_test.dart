import 'package:ex_piliplus/grpc/bilibili/app/im/v1.pb.dart'
    show Session, SessionInfo, MsgSummary, Unread;
import 'package:ex_piliplus/pages/whisper/widgets/mobile_inbox.dart';
import 'package:ex_piliplus/pages/whisper/widgets/swipe_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('search and unread filtering preserve source indices', () {
    final sessions = [
      Session(sessionInfo: SessionInfo(sessionName: 'Other')),
      Session(
        sessionInfo: SessionInfo(sessionName: 'Blue'),
        unread: Unread(style: .UNREAD_STYLE_DOT),
      ),
      Session(msgSummary: MsgSummary(rawMsg: 'Blue')),
      Session(
        sessionInfo: SessionInfo(sessionName: 'Blue Moon'),
        unread: Unread(style: .UNREAD_STYLE_NUMBER),
      ),
    ];
    expect(matchingSessions(sessions, '  bLUe', false), [1, 2, 3]);
    expect(matchingSessions(sessions, 'blue', true), [1, 3]);
    sessions[1].clearUnread();
    expect(matchingSessions(sessions, '', true), [3]);
  });

  testWidgets('four shortcuts fit a narrow screen with accessibility text', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
            child: SizedBox(
              width: 304,
              child: Row(
                children: [
                  for (int i = 0; i < 4; i++)
                    Expanded(
                      child: InboxShortcut(
                        index: i,
                        title: 'System notifications',
                        count: i == 0 ? 345 : 0,
                        onTap: () {},
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('99+'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'swipes reveal read or management, never delete on release, spare the back edge',
    (tester) async {
      int ticks = 0;
      final calls = <String>[];
      SessionAction action(String name) => (
        icon: Icons.star,
        color: Colors.blue,
        label: name,
        invoke: () {
          calls.add(name);
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 350,
              child: SwipeSession(
                read: action('read'),
                trailing: [action('pin'), action('mute'), action('delete')],
                pulse: () {
                  ticks++;
                },
                child: const SizedBox(
                  width: 350,
                  height: 78,
                  child: Text('Ada'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.dragFrom(const Offset(8, 40), const Offset(120, 0));
      await tester.pumpAndSettle();
      expect(find.text('read'), findsNothing);
      await tester.dragFrom(const Offset(250, 40), const Offset(-219, 0));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      expect(find.text('delete'), findsOneWidget);
      await tester.tap(find.text('mute'));
      await tester.pumpAndSettle();
      expect(calls, ['mute']);
      await tester.dragFrom(const Offset(100, 40), const Offset(85, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('read'));
      await tester.pumpAndSettle();
      expect(calls, ['mute', 'read']);
      expect(ticks, 2);
      expect(tester.takeException(), isNull);
    },
  );
}
