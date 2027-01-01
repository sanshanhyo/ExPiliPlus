import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/services/lua/workshop_catalog.dart';

void main() {
  late Directory temp;
  late LuaService host;
  late WorkshopCatalog catalog;
  late Map<String, Object?> index;
  late String? source;
  late int reads;
  late int probes;
  const ident = 'fixture.item';
  String digest(String text) => sha256.convert(utf8.encode(text)).toString();
  Map<String, Object?> row(String version) => {
    'id': ident,
    'name': 'Fixture',
    'author': 'Author',
    'description': 'Test',
    'category': 'tools',
    'version': version,
    'minSdk': '1.0.0',
    'permissions': ['video.read'],
    'platforms': [Platform.operatingSystem],
    'sha256': digest(version),
    'commit': 'a' * 40,
    'path': 'plugins/$ident/$version/main.lua',
    'changelog': 'test',
  };
  Future<void> start() async {
    host = LuaService.forTesting((s, h, ctx) async {
      if (h.isNotEmpty) return ctx;
      probes++;
      return {
        'api': 1,
        'id': ident,
        'name': 'Fixture',
        'version': s,
        'hooks': ['card'],
        'permissions': ['video.read'],
        'options': [
          {'key': 'flag', 'label': 'Flag', 'type': 'bool', 'value': false},
        ],
      };
    });
    catalog = WorkshopCatalog.forTesting(
      plugins: const [],
      categories: const {},
      loader: (uri, maxBytes) async {
        reads++;
        if (source == null) throw const HttpException('offline');
        if (uri == WorkshopCatalog.indexUri) {
          return Uint8List.fromList(utf8.encode(jsonEncode(index)));
        }
        expect(uri.host, 'raw.githubusercontent.com');
        expect(uri.pathSegments[2], 'a' * 40);
        return Uint8List.fromList(utf8.encode(source!));
      },
    );
    await host.init(temp.path);
    await catalog.attach(temp.path, host);
  }

  Future<void> restart() async {
    await host.shutdown();
    host.dispose();
    catalog.dispose();
    await start();
  }

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('workshop-');
    probes = 0;
    reads = 0;
    source = '1.0.0';
    index = {
      'schemaVersion': 1,
      'revision': 1,
      'categories': [
        {'id': 'tools', 'name': 'Tools'},
      ],
      'plugins': [row('1.0.0')],
      'featured': [ident],
      'revoked': <String>[],
    };
    await start();
  });
  tearDown(() async {
    await host.shutdown();
    host.dispose();
    catalog.dispose();
    await temp.delete(recursive: true);
  });
  Future<void> install(String version, {String? previous}) async {
    source = version;
    index['plugins'] = [row(version)];
    index['revision'] = (index['revision'] as int) + 1;
    await catalog.refresh();
    final e = catalog.plugins.single;
    await catalog.install(e, await catalog.source(e), previousDigest: previous);
  }

  test(
    'source-free v1 progress is archived without granting or reserving IDs',
    () async {
      final file = File('${temp.path}/lua/v1.json');
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode({
          'yuri.dice': {
            'state': {'score': 12},
            'approval': 'old',
            'pinned': true,
          },
          'local.copy': {
            'source': 'metadata',
            'manifest': {
              'api': 1,
              'id': 'local.copy',
              'name': 'Local',
              'hooks': ['widget'],
            },
          },
        }),
      );
      await restart();
      expect(host.scripts.single.id, 'local.copy');
      expect(host.scripts.single.enabled, isFalse);
      expect(probes, 0);
      await host.migrateHomePins((_) => fail('unexpected legacy pin'));
      await host.flush();
      final data = jsonDecode(await file.readAsString());
      expect(data['@retired']['yuri.dice'], {
        'state': {'score': 12},
      });
      expect(data['local.copy']['source'], 'metadata');
      expect(data.containsKey('yuri.dice'), false);
      await restart();
      expect(host.scripts.single.id, 'local.copy');
      final layout = StudioLayout.fromMap(const {
        'home': {
          'items': ['header', 'lua:yuri.dice', 'lua:local.copy', 'feed'],
        },
        'player': {
          'items': ['play', 'lua:yuri.replay', 'fullscreen'],
        },
      });
      expect(layout.items(.home), ['header', 'lua:local.copy', 'feed']);
      expect(layout.items(.player), ['play', 'fullscreen']);
    },
  );
  test('empty catalog, cache, revoked and old registry protections', () async {
    await catalog.checkInstalled();
    expect(reads, 0);
    index['plugins'] = [];
    index['featured'] = [];
    await catalog.refresh();
    expect(catalog.plugins, isEmpty);
    expect(catalog.categories.keys, ['tools']);
    await restart();
    expect(catalog.offline, true);
    source = null;
    await catalog.refresh();
    expect(catalog.offline, true);
    expect(catalog.categories.keys, ['tools']);
    source = '1.0.0';
    index['revision'] = 3;
    index['revoked'] = [digest('bad')];
    await catalog.refresh();
    expect(catalog.error, isNull);
    index['revision'] = 2;
    await catalog.refresh();
    expect(catalog.error, isNotNull);
    index['revision'] = 4;
    index['revoked'] = [];
    await catalog.refresh();
    expect(catalog.error, isNotNull);
    expect(host.scripts, isEmpty);
  });
  test('updates are pinned, disabled and reversible across restart', () async {
    await install('1.0.0');
    expect(host.scripts.single.workshopDigest, digest('1.0.0'));
    expect(host.scripts.single.enabled, isFalse);
    await expectLater(host.setEnabled(ident, true), throwsStateError);
    await host.setEnabled(ident, true, approved: true);
    await host.setOption(ident, 'flag', true);
    await expectLater(host.save('custom', replaceId: ident), throwsStateError);
    await install('1.1.0', previous: digest('1.0.0'));
    expect(host.scripts.single.enabled, isFalse);
    await restart();
    expect(host.scripts.single.rollbackVersion, '1.0.0');
    expect(host.scripts.single.values['flag'], true);
    await host.rollbackWorkshop(ident);
    expect(host.scripts.single.enabled, isFalse);
    expect(host.scripts.single.version, '1.0.0');
    expect(host.scripts.single.canRollback, isFalse);
    await host.remove(ident);
    expect(host.scripts, isEmpty);
  });
  test('wrong hash, source path, permission mismatch, local ID conflict leave user code untouched', () async {
    expect(
      () =>
          WorkshopEntry.fromJson({...row('1.0.0'), 'path': 'plugins/../x.lua'}),
      throwsFormatException,
    );
    await catalog.refresh();
    final e = catalog.plugins.single;
    source = 'broken';
    await expectLater(catalog.source(e), throwsFormatException);
    await expectLater(catalog.install(e, 'broken'), throwsFormatException);
    expect(probes, 0);
    await expectLater(
      host.installWorkshop(
        '1.0.0',
        id: ident,
        name: e.name,
        version: e.version,
        sha256: e.sha256,
        permissions: [],
      ),
      throwsFormatException,
    );
    expect(host.scripts, isEmpty);
    await host.save('0.9.0');
    await expectLater(catalog.install(e, '1.0.0'), throwsStateError);
    expect(host.scripts.single.source, '0.9.0');
    expect(host.scripts.single.workshopDigest, isNull);
    await host.revokeWorkshop([digest('0.9.0')]);
    expect(host.scripts.single.revoked, isFalse);
  });
  test('revoked revisions cannot run, be reinstalled or rolled back', () async {
    await install('1.0.0');
    await install('1.1.0', previous: digest('1.0.0'));
    await host.setEnabled(ident, true, approved: true);
    await host.revokeWorkshop([digest('1.0.0'), digest('1.1.0')]);
    expect(host.active('card'), isEmpty);
    await restart();
    expect(host.scripts.single.revoked, isTrue);
    expect(host.scripts.single.canRollback, isFalse);
    await expectLater(host.rollbackWorkshop(ident), throwsStateError);
    await expectLater(
      host.setEnabled(ident, true, approved: true),
      throwsStateError,
    );
    await host.remove(ident);
    await restart();
    await expectLater(
      catalog.install(catalog.plugins.single, '1.1.0'),
      throwsFormatException,
    );
  });
}
