import 'package:package_info_plus/package_info_plus.dart';
import 'package:yuri/build_config.dart';

/// Display metadata only. Update eligibility still uses the release defines.
abstract final class AboutVersion {
  static final String? configured = label(
    BuildConfig.versionName,
    const bool.hasEnvironment('pili.code') ? '${BuildConfig.versionCode}' : '',
  );

  static final String? commitHash =
      RegExp(r'^[a-fA-F0-9]{7,64}$').hasMatch(BuildConfig.commitHash)
      ? BuildConfig.commitHash
      : null;

  static const int? buildTime = BuildConfig.buildTime > 0
      ? BuildConfig.buildTime
      : null;

  static String? label(String version, String buildNumber) {
    final name = version.trim();
    if (name.isEmpty || name == 'SNAPSHOT' || name == 'N/A') return null;
    final number = buildNumber.trim();
    // Preview names already contain +build.N. Apple may repeat the version
    // when a separate build number is unavailable.
    if (name.contains('+') || number.isEmpty || number == name) return name;
    return '$name+$number';
  }

  static Future<String?> load() async {
    if (configured != null) return configured;
    try {
      final info = await PackageInfo.fromPlatform();
      return label(info.version, info.buildNumber);
    } on Exception {
      // Some platforms or embedded runners do not expose package metadata.
      return null;
    }
  }
}
