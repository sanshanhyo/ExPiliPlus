import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guard the dependencies removed from the app bootstrap, playback and feeds.
/// Resolve relative imports too, so moving a file between directories does not
/// accidentally make a forbidden dependency invisible.
Set<String> _dependencies(String path) {
  final source = File('lib/$path').readAsStringSync();
  final from = Uri.parse('package:ex_piliplus/$path');
  final directives = RegExp(
    r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
    multiLine: true,
  );
  return {
    for (final match in directives.allMatches(source))
      from
          .resolve(match[1]!)
          .toString()
          .replaceFirst('package:ex_piliplus/', ''),
  };
}

void main() {
  test('application entry point owns bootstrapping, never shared state', () {
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true, followLinks: false).whereType<File>()) {
      final path = file.path.replaceAll('\\', '/').substring(4);
      if (!path.endsWith('.dart') || path.endsWith('.pb.dart')) continue;
      expect(_dependencies(path), isNot(contains('main.dart')), reason: path);
    }
  });

  test('feed queries depend on supplied state, not owner controllers', () {
    for (final file in [
      'pages/dynamics_tab/controller.dart',
      'pages/dynamics/desktop_controller.dart',
    ]) {
      expect(
        _dependencies(file).intersection({
          'pages/dynamics/controller.dart',
          'pages/main/controller.dart',
        }),
        isEmpty,
        reason: file,
      );
    }
  });

  test('playback controller does not construct the download or header UI', () {
    final controller = _dependencies('pages/video/controller.dart');
    expect(
      controller.where((p) => p.startsWith('pages/video/download_panel/')),
      isEmpty,
    );
    expect(
      controller,
      isNot(contains('pages/video/widgets/header_control.dart')),
    );
    expect(
      _dependencies('pages/video/download_panel/view.dart'),
      isNot(contains('pages/video/controller.dart')),
    );
  });

  test('share sheet receives content from its callers', () {
    expect(
      _dependencies('pages/save_panel/view.dart').intersection({
        'pages/video/reply/widgets/reply_item_grpc.dart',
        'pages/dynamics/widgets/dynamic_panel.dart',
        'pages/dynamics/widgets/author_panel.dart',
      }),
      isEmpty,
    );
  });
}
