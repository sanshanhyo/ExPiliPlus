import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

YamlMap _read(String path) =>
    loadYaml(File(path).readAsStringSync()) as YamlMap;

void main() {
  final packages = _read('pubspec.lock')['packages'] as YamlMap;

  test('dependency resolution needs only the SDK, pub.dev and this tree', () {
    for (final entry in packages.entries) {
      final name = entry.key as String;
      final package = entry.value as YamlMap;
      final description = package['description'];
      switch (package['source']) {
        case 'sdk':
          continue;
        case 'hosted':
          expect(description['url'], 'https://pub.dev', reason: name);
          expect(
            description['sha256'],
            matches(r'^[a-f0-9]{64}$'),
            reason: name,
          );
        case 'path':
          final path = 'third_party/$name';
          expect(description['relative'], isTrue, reason: name);
          expect(description['path'], path, reason: name);
          final manifest = _read('$path/pubspec.yaml');
          expect(manifest['name'], name);
          expect(manifest['version'], package['version'], reason: name);
          expect(
            File('$path/LICENSE').lengthSync(),
            greaterThan(0),
            reason: name,
          );
        default:
          fail('Unexpected dependency source for $name: ${package['source']}');
      }
    }
  });

  test('local package manifests cannot silently reintroduce Git sources', () {
    for (final path in [
      'pubspec.yaml',
      for (final entry in packages.entries)
        if (entry.value['source'] == 'path')
          'third_party/${entry.key}/pubspec.yaml',
    ]) {
      final manifest = _read(path);
      for (final section in [
        'dependencies',
        'dependency_overrides',
        'dev_dependencies',
      ]) {
        final deps = manifest[section] as YamlMap?;
        if (deps == null) continue;
        for (final entry in deps.entries) {
          final value = entry.value;
          if (value is YamlMap) {
            expect(
              value.containsKey('git'),
              isFalse,
              reason: '$path: ${entry.key}',
            );
          }
        }
      }
    }
  });
}
