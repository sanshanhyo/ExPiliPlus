import 'package:ex_piliplus/pages/audio/controller.dart';
import 'package:ex_piliplus/pages/audio/mobile_audio_session.dart';
import 'package:ex_piliplus/pages/audio/mobile_mini_player.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeAudio extends AudioController {
  int opened = 0;
  int closed = 0;
  bool suspended = false;
  // This fake intentionally skips the real gRPC requests and media player.
  @override
  // ignore: must_call_super
  void onInit() {
    opened++;
  }

  @override
  void onClose() {
    closed++;
  }

  @override
  void suspendForVideo() => suspended = true;
  @override
  void reclaimControls() => suspended = false;
}

PageRoute<void> _route(String name) => MaterialPageRoute<void>(
  settings: RouteSettings(name: name),
  builder: (_) => const SizedBox.shrink(),
);

void main() {
  testWidgets('minimize and restore keep the same queue, position and player', (
    tester,
  ) async {
    final session = MobileAudioSession(create: _FakeAudio.new);
    final route = _route('/audio');
    final full = session.acquire(route, restore: false) as _FakeAudio;
    full.position.value = 178;
    full.index = 5;
    session.detach(route);
    await tester.pump();
    expect(session.mini.value, same(full));
    final restored = _route('/audio');
    expect(session.acquire(restored, restore: true), same(full));
    await tester.pump();
    expect(session.mini.value, isNull);
    expect(full.opened, 1);
    expect(full.position.value, 178);
    expect(full.index, 5);
    session.detach(restored);
    await tester.pump();
    session.stop(full);
    expect(full.closed, 1);
    expect(session.mini.value, isNull);
  });
  testWidgets('hidden player is stopped once on a new source or video', (
    tester,
  ) async {
    final session = MobileAudioSession(create: _FakeAudio.new);
    final route = _route('/audio');
    final first = session.acquire(route, restore: false) as _FakeAudio;
    session.detach(route);
    await tester.pump();
    final next = session.acquire(route, restore: false) as _FakeAudio;
    expect(first.closed, 1);
    session.detach(route);
    await tester.pump();
    session.stop(first);
    expect(session.mini.value, same(next));
    session.didChangeTop(_route('/videoV?cid=2'), route);
    await tester.pump();
    expect(next.closed, 1);
    expect(session.mini.value, isNull);
  });
  testWidgets('covered full player yields callbacks until live page pops', (
    tester,
  ) async {
    final session = MobileAudioSession(create: _FakeAudio.new);
    final route = _route('/audio');
    final live = _route('/liveRoom');
    final active = session.acquire(route, restore: false) as _FakeAudio;
    session.didChangeTop(live, route);
    expect(active.suspended, isTrue);
    expect(active.closed, 0);
    session.didChangeTop(route, live);
    expect(active.suspended, isFalse);
    session.detach(route);
    await tester.pump();
    expect(session.mini.value, same(active));
    session.shutdown();
  });
  test(
    'media, keyboard composers and fullscreen surfaces never receive a dock',
    () {
      for (final name in [
        '/audio',
        '/videoV',
        '/liveRoom',
        '/articlePage',
        '/whisperDetail',
        '/dynamicDetail',
        '/mainReply',
        '/setting',
        null,
      ]) {
        expect(MobileAudioDock.accepts(name), isFalse);
      }
      expect(MobileAudioDock.accepts('/member?mid=3'), isTrue);
      expect(MobileAudioDock.accepts('/searchResult'), isTrue);
    },
  );
}
