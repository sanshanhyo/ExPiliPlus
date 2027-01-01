import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:yuri/common/constants.dart';
import 'package:yuri/utils/release_service.dart';
import 'package:yuri/utils/update_policy.dart';

void main() {
  final digest = 'a' * 64;
  JsonRelease asset(String name, {String version = '2.0.0'}) => {
    'name': name,
    'size': 999,
    'digest': 'sha256:$digest',
    'browser_download_url':
        '${Constants.sourceCodeUrl}/releases/download/v$version/$name',
  };
  final files = {
    'android': {
      'android_2.0.0_arm64-v8a.apk': 'arm64-v8a',
      'android_2.0.0_armeabi-v7a.apk': 'armeabi-v7a',
    },
    'ios': {'ios_2.0.0.ipa': 'arm64'},
    'macos': {'macos_2.0.0.dmg': 'universal'},
    'windows': {
      'windows_2.0.0_x64_setup.exe': 'x64',
      'windows_2.0.0_x64_portable.zip': 'x64',
    },
  };
  final assets = [
    for (final platform in files.values)
      for (final name in platform.keys) asset('Yuri_$name'),
  ];
  final row = <String, dynamic>{
    'tag_name': 'v2.0.0',
    'assets': assets,
    'body': 'Release body',
  };
  final manifest = <String, dynamic>{
    'schema': 1,
    'version': '2.0.0',
    'build': 20000,
    'codename': 'Gamemode ONE',
    'channel': 'stable',
    'theme': {'light': '#9955FF', 'dark': '#CEB8FF'},
    'assets': [
      for (final entry in files.entries)
        for (final file in entry.value.entries)
          <String, dynamic>{
            'name': 'Yuri_${file.key}',
            'platform': entry.key,
            'arch': file.value,
            'size': 999,
            'sha256': digest,
            'url': asset('Yuri_${file.key}')['browser_download_url'],
          },
    ],
  };
  for (final platform in files.keys) {
    test(
      '$platform selects only supported release packages with or without a manifest',
      () {
        final catalog = ReleaseCatalog(
          platform: platform,
          installed: '1.0.3',
          build: 5938,
          architectures: const ['armeabi-v7a', 'arm64-v8a'],
        );
        final expected = platform == 'android'
            ? ['Yuri_android_2.0.0_armeabi-v7a.apk']
            : files[platform]!.keys.map((e) => 'Yuri_$e');
        for (final entry in [
          catalog.parse(row),
          catalog.parse(row, manifest: manifest),
        ]) {
          expect(entry.assets.map((f) => f.name), orderedEquals(expected));
          expect(entry.canDownload, isTrue);
          expect(entry.changelog, 'Release body');
          expect(entry.codename, 'Gamemode ONE');
        }
      },
    );
  }
  test('legacy install sees stable 2.0 and ignores drafts and prereleases', () {
    final rows = [
      <String, dynamic>{'tag_name': 'v1.0.3'},
      row,
      <String, dynamic>{'tag_name': 'v3.0.0', 'draft': true},
      <String, dynamic>{'tag_name': 'v2.1.0', 'prerelease': true},
      <String, dynamic>{'tag_name': 'v3.0.1-beta.1'},
    ];
    final decision = UpdatePolicy.evaluate(
      currentVersion: '1.0.3',
      isReleaseBuild: true,
      releases: rows,
    );
    expect(decision.type, UpdateDecisionType.updateAvailable);
    expect(decision.release?['tag_name'], 'v2.0.0');
    expect(ReleaseCatalog.stable(rows), [row, rows.first]);
    expect(ReleaseCatalog.seriesName('2.0.3'), 'Gamemode ONE');
    expect(ReleaseCatalog.seriesName('2.1.0'), isEmpty);
  });
  test('no downgrades or mismatched descriptors', () {
    for (final current in ['2.0.0', '2.1.0']) {
      final catalog = ReleaseCatalog(
        platform: 'macos',
        installed: current,
        build: 19999,
      );
      expect(catalog.parse(row, manifest: manifest).canDownload, isFalse);
    }
    const catalog = ReleaseCatalog(
      platform: 'macos',
      installed: '1.0.3',
      build: 20000,
    );
    expect(catalog.parse(row, manifest: manifest).canDownload, isFalse);
    for (final extra in [
      {'channel': 'dev'},
      {'version': '2.1.0'},
      {'schema': 2},
    ]) {
      expect(
        () => catalog.parse(row, manifest: {...manifest, ...extra}),
        throwsFormatException,
      );
    }
    expect(
      () => ReleaseCatalog.verified(row, {...assets.first, 'size': 6}),
      throwsFormatException,
    );
    expect(
      () => ReleaseCatalog.verified(row, {...assets.first, 'sha256': 'c' * 64}),
      throwsFormatException,
    );
    expect(
      () => ReleaseCatalog.asset(row, {
        ...assets.first,
        'browser_download_url': 'https://example.com/setup.exe',
      }),
      throwsFormatException,
    );
  });
  test(
    'no Dev or mismatched package may masquerade as a supported release',
    () {
      const catalog = ReleaseCatalog(
        platform: 'ios',
        installed: '1.0.3',
        build: 5938,
      );
      final inputs = [
        'Yuri_ios_2.0.0_dev.ipa',
        'YuriDev_ios_2.0.0.ipa',
        'Yuri_ios_2.0.1.ipa',
        'Yuri_ios_2.0.0.ipa.sha256',
      ];
      expect(
        catalog.parse({
          ...row,
          'assets': inputs.map(asset).toList(),
        }).assets,
        isEmpty,
      );
    },
  );
  test('Dev preview is local and never eligible to download', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    PackageInfo.setMockInitialValues(
      appName: 'Yuri Dev',
      packageName: 'io.github.sanshanhyo.expiliplus.localdev',
      version: '2.0.0',
      buildNumber: '20000',
      buildSignature: '',
    );
    expect(await ReleaseService.check(force: true), isNull);
    final current = ReleaseService.current;
    expect(current.isPreview, isTrue);
    expect(current.canDownload, isFalse);
    expect(current.codename, 'Gamemode ONE');
    final history = await ReleaseService.history();
    expect(history.map((e) => e.version), ['2.0.0', '1.0.3']);
    expect(history.every((e) => e.assets.isEmpty), isTrue);
    expect(
      await ReleaseService.download(
        current,
        const ReleaseAsset(name: 'x', url: '', size: 1),
      ),
      isFalse,
    );
  });
}
