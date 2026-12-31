import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ffi';

import 'package:media_kit/ffi/ffi.dart';
import 'package:media_kit/generated/libmpv/bindings.dart' as mpv;
import 'package:yuri/plugin/pl_player/utils/lua_frame_probe.dart';

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:yuri/plugin/pl_player/utils/lua_audio_probe.dart';
import 'package:yuri/services/lua/lua_audio.dart';
import 'package:yuri/services/lua/lua_av.dart';
import 'package:yuri/services/lua/lua_commands.dart';
import 'package:yuri/services/lua/lua_invocation.dart';
import 'package:yuri/services/lua/lua_media.dart';

typedef _Map = Map<String, Object?>;

LuaInvocation _call(
  String method, {
  String scope = 'A',
  bool gesture = true,
  _Map args = const {},
  Set<String> grants = const {
    'video.read',
    'media.frame',
    'media.read',
    'media.analyze',
  },
}) => LuaInvocation(
  method: method,
  args: args,
  permissions: grants,
  scriptId: 'test',
  scope: scope,
  interactive: gesture,
  directory: Directory.systemTemp,
  library: (_) async => {},
  isActive: () => true,
);

Uint8List _tone() {
  final d = ByteData(44 + 16000 * 2);
  void tag(int at, String tag) =>
      d.buffer.asUint8List().setAll(at, ascii.encode(tag));
  void w(int at, int value) => d.setUint32(at, value, Endian.little);
  void s(int at, int value) => d.setInt16(at, value, Endian.little);
  tag(0, 'RIFF');
  w(4, d.lengthInBytes - 8);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  w(16, 16);
  s(20, 1);
  s(22, 1);
  w(24, 16000);
  w(28, 32000);
  s(32, 2);
  s(34, 16);
  tag(36, 'data');
  w(40, 32000);
  for (int i = 0; i < 8000; i++) {
    s(44 + 2 * i, (16384 * math.sin(2 * math.pi * 1000 * i / 16000)).round());
  }
  return d.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'bounded WAV analysis distinguishes sample amplitude and silent sections',
    () {
      final bytes = _tone();
      final a = analyzeLuaWave(bytes, 0);
      expect(a['peak'], closeTo(0.5, 0.001));
      expect(a['dbfs'], closeTo(-9.03, .02));
      expect(a['dominantHz'], closeTo(1000, .1));
      expect(a['durationMs'], 500);
      expect(a['waveform'], hasLength(64));
      expect(a['spectrum'], hasLength(64));
      expect(a['silent'], isFalse);
      final b = analyzeLuaWave(bytes, 500);
      expect(b['dominantHz'], isNull);
      expect(b['silent'], isTrue);
      expect(b['silence'], [
        {'startMs': 500, 'endMs': 1000},
      ]);
      expect(b['dbfs'], -120);
      expect(() => analyzeLuaWave(bytes, 1000), throwsFormatException);
      bytes[32] = 0;
      expect(() => analyzeLuaWave(bytes, 0), throwsFormatException);
      expect(() => analyzeLuaWave(Uint8List(20), 0), throwsFormatException);
    },
  );

  test('only bounded public technical fields leave the player', () {
    final state = PlayerState(
      tracks: const Tracks(
        video: [
          VideoTrack(
            'secret path',
            'secret title',
            null,
            codec: 'h264',
            fps: 60,
            selected: true,
          ),
        ],
        audio: [
          AudioTrack('a', 'private track', null, codec: 'aac', selected: true),
        ],
      ),
      audioParams: const AudioParams(channelCount: 2, sampleRate: 44100),
      videoParams: const VideoParams(w: 1920, h: 1080, primaries: 'bt.709'),
    );
    final v = luaAvSnapshot(
      state: state,
      session: 's',
      positionMs: 33,
      durationMs: 1000,
      audioCandidate: false,
      frameCandidate: true,
    );
    expect(v['audioCodec'], 'aac');
    expect(v['videoCodec'], 'h264');
    expect(v['sampleRate'], 44100);
    expect(v['width'], 1920);
    expect(v['fps'], 60);
    expect(v['rms'], isNull);
    expect(jsonEncode(v), isNot(contains('secret')));
    expect(jsonEncode(v), isNot(contains('private')));
  });
  test(
    'session, gesture, permissions and argument whitelist before invocation',
    () async {
      final old = LuaCommandBridge.playback;
      addTearDown(() => LuaCommandBridge.playback = old);
      var count = 0;
      LuaCommandBridge.playback = (call) async => ++count;
      const session = {'session': 'token'};
      expect(await runLuaCommand(_call('player.media')), 1);
      expect(await runLuaCommand(_call('player.frame', args: session)), 2);
      await expectLater(
        runLuaCommand(_call('player.frame', gesture: false, args: session)),
        throwsStateError,
      );
      await expectLater(
        runLuaCommand(_call('player.frame')),
        throwsFormatException,
      );
      await expectLater(
        runLuaCommand(_call('player.audio', args: session)),
        throwsStateError,
      );
      await expectLater(
        runLuaCommand(
          _call(
            'player.audio',
            grants: {'video.read', 'media.audio', 'media.local'},
            args: {...session, 'url': 'unknown'},
          ),
        ),
        throwsFormatException,
      );
      expect(count, 2);
    },
  );
  test('concurrent audio/frame loads do not stall playback or expose a file failure', () async {
    final cap = LuaAvBudget();
    final waiting = Completer<_Map?>();
    final first = cap.sample(frame: true, load: () => waiting.future);
    expect(
      (await cap.sample(
        frame: false,
        load: () async => fail('busy'),
      ))['reason'],
      'budget',
    );
    waiting.completeError(const FileSystemException('private'));
    expect((await first)['reason'], 'unsupported');
    expect(
      (await cap.sample(
        frame: true,
        load: () async => fail('too soon'),
      ))['reason'],
      'budget',
    );
  });
  test('a captured UGC frame yields a scoped 32x32 sample only', () async {
    final bytes = Uint8List(4096);
    for (int i = 1; i < 4096; i += 2) {
      bytes[i] = 255;
    }
    final image = (width: 128, height: 72, rgba: bytes);
    addTearDown(() => LuaMedia.forget('A'));
    final summary = LuaMedia.consumeFrame(_call('player.frame'), image);
    expect(summary!['width'], 128);
    expect(summary['height'], 72);
    expect(summary['brightness'], closeTo(.587, .01));
    final args = {'id': summary['id'], 'width': 32, 'height': 32};
    final pixels = await runLuaMedia(_call('media.pixels', args: args)) as Map;
    expect(base64Decode(pixels['rgba']), hasLength(4096));
    expect(
      await runLuaMedia(_call('media.pixels', scope: 'B', args: args)),
      isNull,
    );
    expect(
      LuaMedia.consumeFrame(_call('player.frame', gesture: false), image),
      isNull,
    );
  });
  test(
    'local decoder rejects non-download sources before loading a backend',
    () {
      expect(
        decodeLocalProbe('unused', '/root', '/root/not-media.txt', 0),
        isNull,
      );
      expect(
        decodeLocalProbe('unused', '/root', '/other/audio.m4s', 0),
        isNull,
      );
      expect(
        decodeLocalProbe('unused', '/root', 'https://example.org/audio.m4s', 0),
        isNull,
      );
    },
  );
  const libmpv = String.fromEnvironment('YURI_TEST_MPV_PATH');
  const fixture = String.fromEnvironment('YURI_TEST_AUDIO_DIR');
  if (libmpv.isNotEmpty && fixture.isNotEmpty) {
    test('mpv raw video sample is reduced to a 32x32 RGBA buffer', () {
      final api = mpv.MPV(DynamicLibrary.open(libmpv));
      final ctx = api.mpv_create();
      expect(ctx, isNot(nullptr));
      addTearDown(() => api.mpv_terminate_destroy(ctx));
      for (final e in const {
        'vo': 'null',
        'audio': 'no',
        'pause': 'yes',
        'config': 'no',
        'terminal': 'no',
      }.entries) {
        final k = e.key.toNativeUtf8(), v = e.value.toNativeUtf8();
        final success = api.mpv_set_option_string(ctx, k, v);
        calloc
          ..free(k)
          ..free(v);
        expect(success, greaterThanOrEqualTo(0));
      }
      expect(api.mpv_initialize(ctx), greaterThanOrEqualTo(0));
      final cmd = calloc<Pointer<Uint8>>(3);
      cmd[0] = 'loadfile'.toNativeUtf8();
      cmd[1] = '$fixture/red.mp4'.toNativeUtf8();
      final result = api.mpv_command(ctx, cmd);
      calloc
        ..free(cmd[0])
        ..free(cmd[1])
        ..free(cmd);
      expect(result, greaterThanOrEqualTo(0));
      final timer = Stopwatch()..start();
      while (timer.elapsedMilliseconds < 1200) {
        final id = api.mpv_wait_event(ctx, .05).ref.event_id;
        if (id == mpv.mpv_event_id.MPV_EVENT_PLAYBACK_RESTART) break;
      }
      final frame = readLuaFrame(api, ctx);
      expect(frame, isNotNull);
      expect(frame!.rgba, hasLength(4096));
      expect(frame.width, 128);
      expect(frame.height, 72);
      expect(frame.rgba.first, greaterThan(220));
      expect(frame.rgba[2], lessThan(20));
    });
    test(
      'native mpv samples the selected local AAC without a network request',
      () {
        final result = decodeLocalProbe(
          libmpv,
          fixture,
          '$fixture/audio.m4s',
          250,
        );
        expect(result?['available'], true);
        expect(result?['dominantHz'], closeTo(997, 5));
        expect(result?['startMs'], 250);
        expect(result?['durationMs'], closeTo(500, 25));
      },
    );
  }
}
