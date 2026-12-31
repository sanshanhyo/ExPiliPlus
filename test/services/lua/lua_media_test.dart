import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:yuri/services/lua/lua_media_text.dart';
import 'package:yuri/services/lua/lua_playback.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/services/smart_skip/detector.dart';

void main() {
  Future<LuaService> hostFor(
    String hook,
    Future<Object?> Function(Map<String, Object?>) run,
  ) async {
    final dir = await Directory.systemTemp.createTemp('yuri-media-test-');
    addTearDown(() => dir.delete(recursive: true));
    final host = LuaService.forTesting((source, name, data) async {
      if (name.isEmpty) {
        return {
          'api': 1,
          'id': 'test',
          'name': 'test',
          'hooks': [hook],
          'permissions': switch (hook) {
            'progress' => ['video.read'],
            'playerMenu' => ['video.read', 'player.control'],
            _ => ['$hook.read'],
          },
        };
      }
      return run(data);
    });
    addTearDown(host.dispose);
    await host.init(dir.path);
    await host.save('test');
    await host.setEnabled('test', true, approved: true);
    return host;
  }

  test(
    'script failure installs original subtitle unless the track retired',
    () async {
      final host = await hostFor(
        'subtitle',
        (_) async => throw StateError('failed'),
      );
      final media = LuaMediaText(host);
      final cues = [const SmartSkipCue(startMs: 0, text: 'original')];
      final revision = host.revision;
      Future<String> encode(List<SmartSkipCue> lines) async =>
          lines.single.text;
      expect(
        await media.encodeTrack(cues, revision, () => true, encode),
        'original',
      );
      expect(host.hasHook('subtitle'), isFalse);
      expect(
        await media.encodeTrack(cues, revision, () => false, encode),
        isNull,
      );
    },
  );

  test('revocation during encoding discards modified subtitles', () async {
    final host = await hostFor('subtitle', (_) async => ['modified']);
    final cues = [const SmartSkipCue(startMs: 0, text: 'original')];
    final output = await LuaMediaText(host)
        .encodeTrack(cues, host.revision, () => true, (lines) async {
          if (lines.single.text == 'modified') {
            await host.setEnabled('test', false);
          }
          return lines.single.text;
        });
    expect(output, 'original');
  });

  test(
    'loop validates bounds, owns its reset, and seeks only once per crossing',
    () {
      final loop = LuaLoop();
      for (final range in [
        {'startMs': -1, 'endMs': 1500},
        {'startMs': 200, 'endMs': 1199},
        {'startMs': 500, 'endMs': 2001},
        {'startMs': 1.5, 'endMs': 1500},
        {'startMs': 0, 'endMs': -9223372036854775808},
      ]) {
        loop.update('a', 1, range, 2000);
        expect(loop.active, isFalse);
      }
      loop.update('a', 1, {'startMs': 500, 'endMs': 1500}, 2000);
      expect(loop.rangeFor('b', 1), isNull);
      expect(loop.rangeFor('a', 1), (startMs: 500, endMs: 1500));
      loop.update('b', 1, false, 2000);
      expect(loop.advance(1499, 1), isNull);
      expect(loop.advance(1500, 1), const Duration(milliseconds: 500));
      expect(loop.advance(1530, 1), isNull);
      expect(loop.advance(501, 1), isNull);
      expect(loop.advance(1510, 1), const Duration(milliseconds: 500));
      expect(loop.advance(1510, 2), isNull);
      expect(loop.active, isFalse);
      loop
        ..update('a', 2, {'startMs': 100, 'endMs': 1500}, 2000)
        ..update('a', 2, false, 2000);
      expect(loop.active, isFalse);
    },
  );

  test(
    'progress samples coalesce and reset without sharing in-flight work',
    () async {
      final gate = LuaProgressGate();
      final first = Completer<void>();
      final second = Completer<void>();
      var calls = 0;
      final active = gate.sample(() {
        calls++;
        return first.future;
      });
      for (var i = 0; i < 100; i++) {
        await gate.sample(() async {
          calls++;
        });
      }
      expect(calls, 1);
      gate.reset();
      final next = gate.sample(() {
        calls++;
        return second.future;
      });
      first.complete();
      await active;
      await gate.sample(() async {
        calls++;
      });
      second.complete();
      await next;
      await gate.sample(() async {
        calls++;
      });
      expect(calls, 2);
    },
  );

  test(
    'danmaku batches omit identity, advanced actions and oversized content',
    () async {
      final calls = <List>[];
      final host = await hostFor('danmaku', (ctx) async {
        final rows = ctx['items'] as List;
        calls.add(rows);
        return [for (final row in rows) row['text'] != 'hide'];
      });
      final first = DanmakuElem(
        content: 'hide',
        midHash: 'hidden',
        color: 15,
        progress: 10,
        mode: 1,
      );
      final special = DanmakuElem(content: 'hide', mode: 7);
      final long = DanmakuElem(content: 'L' * 513, mode: 1);
      final input = [
        first,
        special,
        long,
        for (var i = 0; i < 96; i++) DanmakuElem(content: 'keep', mode: 1),
      ];
      final result = await LuaMediaText(host).filter(input, () => true);
      expect(calls.map((c) => c.length), [94, 3]);
      expect(calls.first.first, {
        'text': 'hide',
        'time': 10,
        'color': 15,
        'type': 1,
      });
      expect(result, input.skip(1));
      expect(input.first, same(first));
    },
  );

  test(
    'malformed filter mask returns original list without partial edits',
    () async {
      final host = await hostFor('danmaku', (_) async => [true, 1]);
      final input = [DanmakuElem(content: 'a'), DanmakuElem(content: 'b')];
      expect(await LuaMediaText(host).filter(input, () => true), same(input));
    },
  );

  test('subtitle transformations keep timestamps, permit two lines and omit blank cues', () async {
    final calls = <Object?>[];
    final host = await hostFor('subtitle', (ctx) async {
      calls.add(ctx['items']);
      return [
        '原文\n翻译',
        '',
        'bad\n\ncues',
        '<tag>',
        '00 --> 01',
        '{x}',
        'x' * 513,
      ];
    });
    final original = [
      for (var i = 0; i < 7; i++)
        SmartSkipCue(startMs: i * 1000, endMs: i * 1000 + 950, text: 'word$i'),
    ];
    final updated = await LuaMediaText(host).transform(original, () => true);
    expect((calls.single as List).first, {
      'start': 0,
      'end': 950,
      'text': 'word0',
    });
    expect(updated.first.startMs, 0);
    expect(updated.first.endMs, 950);
    expect(updated.first.text, '原文\n翻译');
    expect(updated.skip(1), original.skip(2));
    expect(original[0].text, 'word0');
  });

  test('a stale source can neither transform another track nor persist media state', () async {
    var current = true;
    final host = await hostFor('subtitle', (_) async {
      current = false;
      return ['stale'];
    });
    final cues = [const SmartSkipCue(startMs: 0, text: 'A')];
    expect(await LuaMediaText(host).transform(cues, () => current), same(cues));
    current = true;
    final progress = await hostFor('progress', (ctx) async {
      current = false;
      return {
        'state': {'count': 1},
      };
    });
    final before = progress.surfaceToken('test');
    expect(
      await progress.call('test', 'progress', {}, stillCurrent: () => current),
      isNull,
    );
    expect(progress.surfaceToken('test'), before);
  });

  test('player menu projects only the public playback context', () async {
    final host = await hostFor('playerMenu', (ctx) async => ctx);
    final context = await host.call('test', 'playerMenu', {
      'positionMs': 1500,
      'durationMs': 30000,
      'session': 'local',
      'event': 'menu',
      'loopStartMs': 100,
      'loopEndMs': 1900,
      'user': 'secret',
      'path': 'private',
      'url': 'secret',
    }) as Map;
    expect(context['event'], 'menu');
    expect(context['session'], 'local');
    expect(context['positionMs'], 1500);
    expect(context['durationMs'], 30000);
    expect(context['loopStartMs'], 100);
    expect(context['loopEndMs'], 1900);
    expect(context.keys, isNot(contains('url')));
    expect(context.keys, isNot(contains('user')));
    expect(context.keys, isNot(contains('path')));
  });
}
