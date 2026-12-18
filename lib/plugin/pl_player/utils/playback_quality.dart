import 'dart:io';

import 'package:ex_piliplus/models/common/video/video_decode_type.dart';
import 'package:ex_piliplus/utils/connectivity_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';

/// Wi-Fi and metered playback preferences are separate only on the platforms
/// where we can actually distinguish them. Desktop Ethernet is not cellular.
enum PlaybackQuality {
  standard(
    SettingBoxKey.defaultVideoQa,
    SettingBoxKey.defaultAudioQa,
    SettingBoxKey.liveQuality,
  ),
  metered(
    SettingBoxKey.defaultVideoQaCellular,
    SettingBoxKey.defaultAudioQaCellular,
    SettingBoxKey.liveQualityCellular,
  );

  const PlaybackQuality(this.videoKey, this.audioKey, this.liveKey);

  final String videoKey;
  final String audioKey;
  final String liveKey;

  int get video =>
      this == standard ? Pref.defaultVideoQa : Pref.defaultVideoQaCellular;
  int get audio =>
      this == standard ? Pref.defaultAudioQa : Pref.defaultAudioQaCellular;
  int get live =>
      this == standard ? Pref.liveQuality : Pref.liveQualityCellular;
  List<VideoDecodeFormatType> get codecs =>
      this == standard ? Pref.preferCodecs : Pref.preferCodecsCellular;

  // On Linux the network manager reports metered connections explicitly.
  static bool get networkAware => PlatformUtils.isMobile || Platform.isLinux;

  static Future<PlaybackQuality> current() => resolve(
    networkAware: networkAware,
    unmetered: () => ConnectivityUtils.isWiFi,
  );

  static Future<PlaybackQuality> resolve({
    required bool networkAware,
    required Future<bool> Function() unmetered,
  }) async => !networkAware || await unmetered() ? standard : metered;
}
