import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuri/grpc/bilibili/main/community/reply/v1.pb.dart'
    show Content, MainListReply, Member, Picture, ReplyInfo;
import 'package:yuri/models/model_hot_video_item.dart';
import 'package:yuri/services/lua/lua_comment_hooks.dart';
import 'package:yuri/services/lua/lua_contract.dart';
import 'package:yuri/services/lua/lua_invocation.dart';
import 'package:yuri/services/lua/lua_media.dart';
import 'package:yuri/services/lua/lua_media_contract.dart';
import 'package:yuri/services/lua/lua_public_video.dart';
import 'package:yuri/services/lua/lua_service.dart';

const _face = 'https://i1.hdslb.com/bfs/face/ab123.jpg?token=hidden';
const _grants = {'media.read', 'media.analyze'};
typedef _Map = Map<String, Object?>;

Future<Object?> _invoke(
  String method,
  _Map args, {
  Set<String> grants = _grants,
  String scope = 'A',
  bool active = true,
}) => runLuaMedia(
  LuaInvocation(
    method: method,
    args: args,
    permissions: grants,
    scriptId: 'test',
    scope: scope,
    interactive: false,
    directory: Directory.systemTemp,
    library: (_) async => throw StateError('no library access'),
    isActive: () => active,
  ),
);

_Map _fields(
  _Map raw, {
  String scope = 'A',
  Set<String> grants = _grants,
  List<String> fields = const [],
}) => projectLuaContentItem(
  LuaMedia.project(raw, scope: scope, permissions: grants, fields: fields),
  'popular',
  fields,
  permissions: grants,
);

Future<Uint8List> _png() async {
  final recorder = ui.PictureRecorder();
  final paint = ui.Paint()..color = const ui.Color(0xffff0000);
  ui.Canvas(recorder)
    ..drawRect(const ui.Rect.fromLTWH(0, 0, 32, 32), paint)
    ..drawRect(
      const ui.Rect.fromLTWH(16, 0, 16, 32),
      paint..color = const ui.Color(0xff000000),
    );
  final picture = recorder.endRecording();
  final image = await picture.toImage(32, 32);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return Uint8List.sublistView(bytes!);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('opaque image IDs survive URL variants but never cross a plugin/actor scope', () {
    _Map video(String face) => LuaPublicVideo.describe(
      HotVideoItemModel.fromJson({
        'title': 'hello',
        'bvid': 'BV1234',
        'duration': 12,
        'owner': {'name': 'owner', 'mid': 1, 'face': face},
        'stat': <String, dynamic>{},
        'pic': 'https://i1.hdslb.com/bfs/archive/cd.png',
      }),
    )!;
    final raw = video(_face);
    expect(jsonEncode(raw), isNot(contains('hdslb')));
    final data = _fields(raw);
    expect(jsonEncode(data), isNot(contains('hidden')));
    final actor = data['author'] as Map;
    final ref = actor['avatar'] as Map;
    expect(ref['id'], matches(r'^[0-9a-f]{32}$'));
    expect(ref['kind'], 'avatar');
    expect((data['owner'] as Map)['avatar'], ref);
    expect((data['cover'] as Map)['kind'], 'cover');
    expect(
      (_fields(video('//i0.hdslb.com/bfs/face/ab123.jpg@44w.webp'))['author']
          as Map)['avatar'],
      ref,
    );
    expect(
      (_fields(raw, scope: 'other')['author'] as Map)['avatar'],
      isNot(ref),
    );
    final filtered = _fields(raw, fields: ['cover']);
    expect(filtered.keys, unorderedEquals(['type', 'source', 'cover']));
    expect(_fields(raw, grants: {})['cover'], isNull);
    expect(
      (projectLuaContentItem(data, 'popular', [])['author'] as Map)['avatar'],
      isNull,
    );
    expect(
      (_fields(video('https://example.org/path'))['author'] as Map)['avatar'],
      isNull,
    );
  });

  test('nested replies carry an approved thumbnail, not a raw URL, before a batch result', () async {
    final temp = await Directory.systemTemp.createTemp('yuri-media-');
    addTearDown(() => temp.delete(recursive: true));
    final calls = <String>[];
    final contexts = <_Map>[];
    final service = LuaService.forTesting((_, hook, ctx) async {
      if (hook.isEmpty) {
        return {
          'id': 'probe',
          'name': 'probe',
          'api': 1,
          'hooks': ['content', 'result'],
          'permissions': [
            'comment.read',
            'content.read',
            'media.read',
            'media.analyze',
          ],
          'contentSources': ['comments'],
          'methods': ['media.analyze'],
        };
      }
      calls.add(hook);
      contexts.add(ctx);
      if (hook == 'content') {
        final author = ((ctx['items'] as List).single['author'] as Map);
        return {
          'requests': [
            {
              'id': 'sample',
              'method': 'media.analyze',
              'args': {
                'ids': [author['avatar']['id']],
              },
            },
          ],
        };
      }
      return [true];
    });
    addTearDown(service.dispose);
    await service.init(temp.path);
    await service.save('fixture');
    await service.setEnabled('probe', true, approved: true);
    final replies = MainListReply(
      replies: [
        ReplyInfo(
          id: Int64(11),
          mid: Int64(99),
          member: Member(face: _face, name: 'actor'),
          content: Content(
            message: 'body',
            pictures: [Picture(imgSrc: _face)],
          ),
        ),
      ],
    );
    await LuaCommentFilter(service).main(replies, null);
    expect(calls, ['content', 'result']);
    expect(jsonEncode(contexts), isNot(contains('hdslb')));
    final row = (contexts.first['items'] as List).single;
    expect(row['author']['avatar']['kind'], 'avatar');
    expect(row['images'][0]['kind'], 'image');
    final response = (contexts.last['responses'] as List).single;
    expect(response['ok'], true);
    expect(response['value'][0]['reason'], 'miss');
  });

  test('CDN thumbnails are rebuilt from known native public paths only', () {
    expect(
      LuaMedia.thumbnailForTest(_face).toString(),
      'https://i0.hdslb.com/bfs/face/ab123.jpg@64w_64h_0e.webp',
    );
    for (final raw in [
      'https://example.org/bfs/face/a.jpg',
      'https://i1.hdslb.com/notes.txt',
      'https://i1.hdslb.com/bfs/face/a.svg',
      'file:///tmp/a.png',
    ]) {
      expect(LuaMedia.thumbnailForTest(raw), isNull);
    }
  });

  test('real PNG decode, fingerprint, batch cache, scope and crop', () async {
    const id = '0123456789abcdef0123456789abcdef';
    await LuaMedia.addTestImage('A', id, await _png());
    const args = {
      'ids': [id, id],
    };
    final summary = await _invoke('media.analyze', args) as List;
    expect(summary.length, 2);
    expect(
      await _invoke('media.fetch', args, grants: {..._grants, 'media.fetch'}),
      summary,
    );
    expect(summary.first, summary.last);
    final first = summary.first as Map;
    expect(first['available'], true);
    expect(first['dHash'], matches(r'^[0-9a-f]{16}$'));
    expect(first['palette'], containsAll(['#FF0000', '#000000']));
    expect(first['brightness'], closeTo(.15, .01));
    expect(
      ((await _invoke(
        'media.analyze',
        args,
        scope: 'B',
      )) as List).first['reason'],
      'expired',
    );
    final pixels = await _invoke('media.pixels', {
      'id': id,
      'width': 1,
      'height': 1,
      'crop': [0, 0, .5, 1],
    }) as Map;
    expect(base64Decode(pixels['rgba']), [255, 0, 0, 255]);
    expect(
      await _invoke('media.similarity', {
        'left': first['dHash'],
        'right': first['dHash'],
      }),
      1,
    );
    expect(
      await _invoke('media.similarity', {
        'left': 'ffffffffffffffff',
        'right': '0000000000000000',
      }),
      0,
    );
    await expectLater(
      _invoke('media.pixels', {'id': id, 'width': 33}),
      throwsFormatException,
    );
    await expectLater(
      _invoke('media.pixels', {
        'id': id,
        'crop': [0, 0, 2, 2],
      }),
      throwsFormatException,
    );
    LuaMedia.forget('A');
    expect(
      (await _invoke('media.analyze', args) as List).first['reason'],
      'expired',
    );
  });

  test('invalid input, inactive and absent grants never read pixels or start a picker', () async {
    for (final e in luaMediaOperations.entries) {
      if (e.key.startsWith('media.') && e.key != 'media.similarity') {
        await expectLater(
          _invoke(e.key, {}, grants: {}),
          throwsFormatException,
        );
      }
    }
    await expectLater(
      _invoke(
        'media.fetch',
        {
          'ids': [_face],
        },
        grants: {..._grants, 'media.fetch'},
      ),
      throwsFormatException,
    );
    await expectLater(
      _invoke('media.pick', {}, grants: {..._grants, 'media.pick'}),
      throwsFormatException,
    );
    await expectLater(
      _invoke('media.analyze', {'ids': List.filled(33, '0' * 32)}),
      throwsFormatException,
    );
    await expectLater(
      _invoke('media.analyze', {
        'ids': ['0' * 32],
      }, active: false),
      throwsFormatException,
    );
  });

  test(
    'composable bounded calculations, Unicode, dates, colors, CSV and matrices',
    () async {
      expect(
        await _invoke('compute.similarity', {'left': '你好', 'right': '你们'}),
        .5,
      );
      final chars =
          await _invoke('compute.text', {'text': ' 你好 👋🏾  '}) as Map;
      expect(chars['compact'], '你好 👋🏾');
      expect(chars['characters'], 7);
      final t = await _invoke('compute.time', {
        'timestamp': 0,
        'offsetMinutes': 480,
      }) as Map;
      expect(t['hour'], 8);
      final stats = await _invoke('compute.stats', {
        'values': [1, 2, 4, 5],
      }) as Map;
      expect(stats['mean'], 3);
      expect(stats['median'], 3);
      expect(
        (await _invoke('compute.color', {'hex': '#FFFFFF'})
            as Map)['luminance'],
        closeTo(1, 1e-5),
      );
      expect(
        await _invoke('compute.matrix', {
          'left': [
            [1, 2],
          ],
          'right': [
            [3],
            [4],
          ],
        }),
        [
          [11],
        ],
      );
      final data = [
        ['a', 'a"b', '1,2', '3\n4'],
      ];
      for (final codec in ['json', 'csv', 'base64']) {
        final value = codec == 'base64' ? '测试✓' : data;
        final encoded = await _invoke('compute.codec', {
          'format': '$codec.encode',
          'value': value,
        });
        expect(
          await _invoke('compute.codec', {
            'format': '$codec.decode',
            'value': encoded,
          }),
          value,
        );
      }
      await expectLater(
        _invoke('compute.codec', {
          'format': 'csv.decode',
          'value': '"unterminated',
        }),
        throwsFormatException,
      );
      await expectLater(
        _invoke('compute.similarity', {'left': '😀' * 257, 'right': ''}),
        throwsFormatException,
      );
    },
  );
}
