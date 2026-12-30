import 'dart:convert' show utf8;

/// mpv counts bytes in length-prefixed EDL components, including non-ASCII
/// file names and unescaped network paths. A single track needs no EDL.
String mediaUri(String video, String? audio, {required bool audioOnly}) {
  if (audio == null || audio.isEmpty) return video;
  if (audioOnly) return audio;
  String segment(String uri) => '%${utf8.encode(uri).length}%$uri';
  return 'edl://!no_clip;!no_chapters;${segment(video)};'
      '!new_stream;!no_clip;!no_chapters;${segment(audio)}';
}
