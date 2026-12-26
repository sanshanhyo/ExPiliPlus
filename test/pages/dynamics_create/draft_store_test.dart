import 'dart:io';

import 'package:ex_piliplus/common/widgets/flutter/text_field/controller.dart';
import 'package:ex_piliplus/models/dynamics/result.dart';
import 'package:ex_piliplus/pages/dynamics_create/draft_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory sandbox;
  late DynamicDraftStore store;
  DynamicDraftStore open([int uid = 123]) => DynamicDraftStore(
    uid,
    root: sandbox.path,
    temp: sandbox.path,
  );
  DynamicDraft draft(
    String title, {
    String? id,
    List<PicModel> images = const [],
  }) => DynamicDraft(
    owner: 123,
    id: id ?? DynamicDraft.newId(),
    images: images,
    data: {
      'title': title,
      'items': DynamicDraft.encodeItems([
        RichTextItem.fromStart('Hi 👋 '),
        RichTextItem.fromStart('@U ', type: .at, rawText: 'U', id: '47'),
        RichTextItem.fromStart(
          ' Poll ',
          type: .vote,
          rawText: 'Poll',
          id: '52',
        ),
        RichTextItem.fromStart(
          ' ',
          type: .emoji,
          rawText: '[smile]',
          emote: Emote(url: 'https://example.test/image', width: 24),
        ),
      ]),
      'topic': {'id': 65, 'name': 'Music'},
      'reply': 'choose',
      'scheduled': 1880000000000,
    },
  );

  setUp(() async {
    sandbox = await Directory.systemTemp.createTemp('draft_test_');
    store = open();
  });
  tearDown(() => sandbox.delete(recursive: true));

  test(
    'restart preserves independent rich drafts and isolates accounts',
    () async {
      final first = draft('one');
      await store.save(first);
      await store.save(draft('two'));
      final drafts = await open().list();
      expect(drafts, hasLength(2));
      final reloaded = drafts.firstWhere((d) => d.id == first.id);
      expect(reloaded.data, first.data);
      final rich = reloaded.decodeItems();
      expect(rich.map((item) => item.range.start), [0, 6, 9, 15]);
      expect(rich[1].id, '47');
      expect(rich[2].type, RichTextType.vote);
      expect(rich[2].id, '52');
      expect(rich[3].emote?.width, 24);
      expect(await open(456).list(), isEmpty);
      await expectLater(open(456).save(first), throwsStateError);
      await expectLater(open(0).list(), throwsStateError);
      await expectLater(store.delete('../'), throwsFormatException);
    },
  );

  test(
    'local files survive picker cleanup and editing a working copy',
    () async {
      final picker = await File('${sandbox.path}/source.jpg')
          .writeAsBytes([1, 2, 3]);
      final first = draft(
        'image',
        images: [
          FilePicModel(path: picker.path),
          OpusPicModel(
            url: 'https://example.test/image',
            width: 45,
            height: 87,
            size: 9,
          ),
        ],
      );
      await store.save(first);
      await picker.delete();
      final reloaded = open();
      final original = (await reloaded.list()).single;
      final copies = await reloaded.workingCopies(original);
      final path = (original.images.first as FilePicModel).path;
      final copy = File((copies.first as FilePicModel).path);
      expect(copy.path, isNot(path));
      expect(await copy.readAsBytes(), [1, 2, 3]);
      expect((copies.last as OpusPicModel).height, 87);
      await DynamicDraftStore.release(copies);
      expect(copy.existsSync(), isFalse);
      expect(File(path).existsSync(), isTrue);
      await reloaded.save(draft('no image', id: first.id));
      expect(File(path).existsSync(), isFalse);
    },
  );

  test('failed image copy preserves the last committed draft', () async {
    final initial = draft('saved');
    await store.save(initial);
    await expectLater(
      store.save(
        draft(
          'bad',
          id: initial.id,
          images: [FilePicModel(path: '${sandbox.path}/missing.jpg')],
        ),
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect((await store.list()).single.data['title'], 'saved');
  });

  test(
    'publication removes only its own draft after pending autosaves',
    () async {
      final original = draft('original');
      await store.save(original);
      final second = draft('pending');
      await Future.wait([
        store.save(second),
        store.save(draft('updated', id: second.id)),
        store.delete(second.id),
      ]);
      expect((await open().list()).single.id, original.id);
    },
  );

  test('discard after autosave restores the original private photo', () async {
    final file = await File('${sandbox.path}/picked.jpg').writeAsBytes([8, 4]);
    final first = draft('initial', images: [FilePicModel(path: file.path)]);
    await store.save(first);
    await file.delete();
    final opened = (await store.list()).single;
    await store.save(draft('edited', id: opened.id), keep: opened);
    expect((await store.list()).single.images, isEmpty);
    await store.save(opened);
    final restored = (await open().list()).single;
    expect(restored.data['title'], 'initial');
    expect(
      await File((restored.images.single as FilePicModel).path).readAsBytes(),
      [8, 4],
    );
  });
}
