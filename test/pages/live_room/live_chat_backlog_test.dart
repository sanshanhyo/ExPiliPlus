import 'package:yuri/pages/live_room/live_chat_backlog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('20 paused bursts preserve anchors and unread count until jump', () {
    final backlog = LiveChatBacklog<int>(500);
    final rendered = List.generate(500, (i) => i - 500);
    final anchor = List.of(rendered);
    for (var pass = 0; pass < 20; pass++) {
      for (var i = 0; i < 100000; i++) {
        backlog.add(pass * 100000 + i);
      }
      expect(backlog.length, 500);
      expect(backlog.unread, (pass + 1) * 100000);
      expect(backlog.flushTo(rendered, following: false), isFalse);
      expect(rendered, anchor);
    }
    expect(backlog.flushTo(rendered, following: true), isTrue);
    expect(rendered, List.generate(500, (i) => 1999500 + i));
    expect(backlog.unread, 0);
    expect(backlog.length, 0);
    expect(backlog.flushTo(rendered, following: true), isFalse);
  });

  test(
    'foreground history stays dense and bounded across repeated resumes',
    () {
      final backlog = LiveChatBacklog<int>(500);
      final rendered = <int>[];
      for (var i = 0; i < 20000; i++) {
        backlog.add(i);
        expect(
          backlog.flushTo(rendered, following: true, trimAfter: 50),
          isTrue,
        );
        expect(rendered.last, i);
        expect(rendered.length, lessThanOrEqualTo(550));
      }
      expect(
        rendered,
        List.generate(rendered.length, (i) => 20000 - rendered.length + i),
      );
      for (var pass = 0; pass < 20; pass++) {
        for (var i = 0; i < 1000; i++) {
          backlog.add(i);
        }
        expect(
          backlog.flushTo(rendered, following: true, trimAfter: 50),
          isTrue,
        );
        expect(rendered.length, 500);
        expect(rendered.first, 500);
        expect(rendered.last, 999);
      }
    },
  );

  test('closed rooms do not retain pending messages', () {
    final room = LiveChatBacklog<int>(3);
    final next = LiveChatBacklog<int>(3);
    room
      ..add(1)
      ..add(2)
      ..add(3)
      ..add(4)
      ..clear();
    next.add(50);
    final fresh = <int>[];
    expect(room.flushTo(fresh, following: true), isFalse);
    expect(next.flushTo(fresh, following: true), isTrue);
    expect(fresh, [50]);
  });
}
