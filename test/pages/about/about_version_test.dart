import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:yuri/pages/about/about_version.dart';

void main() {
  test(
    'unconfigured builds use the native package version and build',
    () async {
      PackageInfo.setMockInitialValues(
        appName: 'Yuri',
        packageName: 'test.yuri',
        version: '2.3.4',
        buildNumber: '5678',
        buildSignature: '',
      );
      expect(
        await AboutVersion.load(),
        AboutVersion.configured ?? '2.3.4+5678',
      );
    },
  );

  test('preserves prerelease and preview labels without repeating builds', () {
    expect(AboutVersion.label('2.0.0-beta.2', '170'), '2.0.0-beta.2+170');
    expect(AboutVersion.label('2.0.0+build.170', '170'), '2.0.0+build.170');
    expect(AboutVersion.label('2.0.0', '2.0.0'), '2.0.0');
    expect(AboutVersion.label('2.0.0', ''), '2.0.0');
  });

  test('omits placeholders without inventing a native build', () {
    for (final name in ['', '  ', 'SNAPSHOT', 'N/A']) {
      expect(AboutVersion.label(name, '1'), isNull);
    }
    if (!const bool.hasEnvironment('pili.hash')) {
      expect(AboutVersion.commitHash, isNull);
    }
    if (!const bool.hasEnvironment('pili.time')) {
      expect(AboutVersion.buildTime, isNull);
    }
  });
}
