import 'package:media_kit/media_kit.dart';
import 'package:yuri/extensions/bridge/lua_media_contract.dart';

/// Deliberately no track title, file path, media URL or raw mpv properties.
Map<String, Object?> luaAvSnapshot({
  required PlayerState state,
  required String session,
  required int positionMs,
  required int durationMs,
  required bool audioCandidate,
  required bool frameCandidate,
  bool? muted,
}) {
  final video = state.videoParams, audio = state.audioParams;
  final v =
      state.tracks.video.where((t) => t.selected).firstOrNull ??
      state.track.video;
  final a =
      state.tracks.audio.where((t) => t.selected).firstOrNull ??
      state.track.audio;
  String? tag(String? s) =>
      s != null && RegExp(r'^[a-zA-Z0-9_.+-]{1,40}$').hasMatch(s) ? s : null;
  return {
    'session': session,
    'positionMs': positionMs,
    'durationMs': durationMs,
    'width': ?video.w ?? v.w ?? (state.width > 0 ? state.width : null),
    'height': ?video.h ?? v.h ?? (state.height > 0 ? state.height : null),
    'rotation': ?video.rotate ?? v.rotate,
    if (v.fps != null && v.fps!.isFinite && v.fps! > 0) 'fps': v.fps!,
    'audioCodec': ?tag(a.codec),
    'videoCodec': ?tag(v.codec),
    'videoBitrate': ?v.bitrate,
    'audioBitrate': ?a.bitrate,
    'audioFormat': ?tag(audio.format),
    'pixelFormat': ?tag(video.pixelformat),
    'primaries': ?tag(video.primaries),
    'transfer': ?tag(video.gamma),
    'sampleRate': ?audio.sampleRate ?? a.samplerate,
    'channels': ?audio.channelCount ?? a.channelscount,
    if (state.volume.isFinite) 'volume': state.volume,
    'muted': ?muted,
    'videoTracks': state.tracks.video
        .where((t) => t.id != 'auto' && t.id != 'no')
        .length,
    'audioTracks': state.tracks.audio
        .where((t) => t.id != 'auto' && t.id != 'no')
        .length,
    'subtitleTracks': state.tracks.subtitle
        .where((t) => t.id != 'auto' && t.id != 'no')
        .length,
    'audioCandidate': audioCandidate,
    'frameCandidate': frameCandidate,
  };
}

/// One backend operation at a time, even if several scripts call together.
final class LuaAvBudget {
  final _clock = Stopwatch()..start();
  int _frameAt = 0, _audioAt = 0;
  bool _busy = false;

  Future<Map<String, Object?>> sample({
    required bool frame,
    required Future<Map<String, Object?>?> Function() load,
  }) async {
    final now = _clock.elapsedMilliseconds;
    if (_busy || now < (frame ? _frameAt : _audioAt)) {
      return {'available': false, 'reason': 'budget'};
    }
    if (frame) {
      _frameAt = now + luaMediaLimits['minFrameIntervalMs']!;
    } else {
      _audioAt = now + luaMediaLimits['minAudioIntervalMs']!;
    }
    _busy = true;
    try {
      final result = await load();
      if (result != null) return result;
    } on Object {
      // A missing decoder, rejected screenshot or disappearing download
      // must not expose a path or interrupt playback.
    } finally {
      _busy = false;
    }
    return {'available': false, 'reason': 'unsupported'};
  }
}
