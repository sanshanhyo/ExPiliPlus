import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/extensions/yuri_contract.dart';

void main() {
  const packages = ['yuri_runtime_native', 'yuri_runtime', 'yuri_runtime_ui'];

  test('runtime packages have no upward dependency on Yuri or Flutter', () {
    final dependencies = RegExp(
      r'''^\s*(?:import|export|part)\s+['"]([^'"]+)['"]''',
      multiLine: true,
    );
    for (final (index, name) in packages.indexed) {
      final dir = Directory('packages/$name/lib').absolute;
      final files = dir
          .listSync(recursive: true, followLinks: false)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'));
      expect(files, isNotEmpty, reason: name);
      for (final file in files) {
        for (final match in dependencies.allMatches(file.readAsStringSync())) {
          final target = match.group(1)!;
          final reason = '${file.path} references $target';
          final uri = Uri.parse(target);
          if (!uri.hasScheme) {
            expect(file.uri.resolveUri(uri).isAbsolute, isTrue, reason: reason);
            expect(
              file.uri.resolveUri(uri).toString(),
              startsWith(dir.uri.toString()),
              reason: reason,
            );
          } else if (uri.scheme == 'package') {
            final dependency = uri.pathSegments.first;
            expect(dependency, isNot('yuri'), reason: reason);
            if (packages.contains(dependency)) {
              expect(
                packages.indexOf(dependency),
                lessThanOrEqualTo(index),
                reason: reason,
              );
            }
            if (name != 'yuri_runtime_ui') {
              expect(
                dependency,
                isNot(anyOf('flutter', 'material_ui', 'cupertino_ui')),
                reason: reason,
              );
            }
          } else {
            expect(uri.scheme, 'dart', reason: reason);
            if (name != 'yuri_runtime_ui') {
              expect(target, isNot('dart:ui'), reason: reason);
            }
          }
        }
      }
    }
  });

  test('runtime package metadata agrees with live capability discovery', () {
    final version = RegExp(r'^version:\s*(\S+)', multiLine: true);
    for (final package in packages) {
      final manifest = File('packages/$package/pubspec.yaml')
          .readAsStringSync();
      expect(
        version.firstMatch(manifest)?.group(1),
        yuriRuntimeVersion,
        reason: package,
      );
    }
    expect(yuriSdkVersion, matches(RegExp(r'^\d+\.\d+\.\d+$')));
    expect(luaApiVersion, isPositive);
    expect(luaNativeAbi, isPositive);
    expect(luaInterpreterVersion, matches(RegExp(r'^\d+\.\d+\.\d+$')));
  });
}
