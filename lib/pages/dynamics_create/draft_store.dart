import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ex_piliplus/common/widgets/flutter/text_field/controller.dart';
import 'package:ex_piliplus/models/dynamics/result.dart'
    show FilePicModel, OpusPicModel, PicModel;
import 'package:ex_piliplus/utils/path_utils.dart';
import 'package:flutter/services.dart' show TextRange;
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

/// The editor owns its working copies. Only relative attachment names are
/// stored, since iOS can move the application container between launches.
class DynamicDraft {
  DynamicDraft({
    required this.id,
    required this.owner,
    required this.data,
    required this.images,
    DateTime? updated,
  }) : updated = updated ?? DateTime.now();

  final String id;
  final int owner;
  final DateTime updated;
  final Map<String, dynamic> data;
  final List<PicModel> images;

  String get fingerprint => jsonEncode([
    data,
    for (final image in images)
      switch (image) {
        FilePicModel(:final path) => path,
        OpusPicModel() => image.toJson(),
      },
  ]);

  static String newId() => const Uuid().v4();

  static List<Map<String, dynamic>> encodeItems(Iterable<RichTextItem> items) =>
      [
        for (final item in items)
          {
            'type': item.isComposing ? RichTextType.text.name : item.type.name,
            'text': item.text,
            if (item.isRich) 'raw': item.rawText,
            'id': ?item.id,
            if (item.emote case final emote?)
              'emote': {'url': emote.url, 'w': emote.width, 'h': emote.height},
          },
      ];

  List<RichTextItem> decodeItems() {
    var offset = 0;
    return (data['items'] as List).map((value) {
      final text = value['text'] as String;
      final start = offset;
      offset += text.length;
      final emote = value['emote'];
      return RichTextItem(
        type: RichTextType.values.byName(value['type']),
        text: text,
        rawText: value['raw'],
        range: TextRange(start: start, end: offset),
        id: value['id'],
        emote: emote == null
            ? null
            : Emote(
                url: emote['url'],
                width: (emote['w'] as num).toDouble(),
                height: (emote['h'] as num).toDouble(),
              ),
      );
    }).toList();
  }
}

class DynamicDraftStore {
  DynamicDraftStore(this.owner, {this.root, this.temp});
  final int owner;
  final String? root;
  final String? temp;
  final _assets = <String, String>{};
  static final _safe = RegExp(r'^[a-f0-9-]{36}$');
  static Future<void> _tail = Future.value();

  // Serialize across composer instances: a late autosave must never undo
  // explicit discard, publication, or a more recent save.
  Future<T> _run<T>(Future<T> Function() action) {
    final task = _tail.then((_) => action());
    _tail = task.then<void>((_) {}, onError: (Object _) {});
    return task;
  }

  Directory get _home {
    if (owner <= 0) throw StateError('No draft account');
    return Directory(
      p.join(root ?? appSupportDirPath, 'dynamic_drafts', '$owner'),
    );
  }

  Directory _folder(String id) {
    if (!_safe.hasMatch(id)) throw const FormatException('Invalid draft');
    return Directory(p.join(_home.path, id));
  }

  static Future<void> release(Iterable<PicModel> images) async {
    for (final image in images.whereType<FilePicModel>()) {
      try {
        await File(image.path).delete();
      } on FileSystemException {
        // The image picker or cropper can already have removed the file.
      }
    }
  }

  Future<void> save(DynamicDraft draft, {DynamicDraft? keep}) => _run(() async {
    if (draft.owner != owner) throw StateError('Draft account mismatch');
    final dir = _folder(draft.id);
    await dir.create(recursive: true);
    final pictures = <Map<String, dynamic>>[];
    // Original attachments remain available for "discard changes" while
    // a restored draft is being edited; committing drops unused originals.
    final used = <String>{
      if (keep != null && keep.id == draft.id && keep.owner == owner)
        for (final photo in keep.images.whereType<FilePicModel>())
          p.basename(photo.path),
    };
    final created = <File>[];
    try {
      for (final image in draft.images) {
        switch (image) {
          case FilePicModel(:final path):
            var name = p.dirname(path) == dir.path
                ? p.basename(path)
                : _assets[path];
            if (name == null || !File(p.join(dir.path, name)).existsSync()) {
              final suffix = p.extension(path);
              name =
                  DynamicDraft.newId() +
                  (RegExp(r'^\.[a-zA-Z0-9]{1,8}$').hasMatch(suffix)
                      ? suffix
                      : '');
              final dest = File(p.join(dir.path, name));
              created.add(dest);
              await File(path).copy(dest.path);
              _assets[path] = name;
            }
            used.add(name);
            pictures.add({'asset': name});
          case OpusPicModel():
            pictures.add({
              'url': image.url,
              'src': image.src,
              'size': image.size,
              'width': image.width,
              'height': image.height,
              'live_url': image.liveUrl,
            });
        }
      }
      final next = File(p.join(dir.path, 'next.json'));
      await next.writeAsString(
        jsonEncode({
          'owner': owner,
          'updated': draft.updated.millisecondsSinceEpoch,
          'data': draft.data,
          'pictures': pictures,
        }),
        flush: true,
      );
      await next.rename(p.join(dir.path, 'draft.json'));
    } catch (_) {
      for (final file in created) {
        try {
          await file.delete();
        } on FileSystemException {
          /* best effort */
        }
      }
      rethrow;
    }
    // Only remove superseded files after the new manifest has committed.
    try {
      await for (final file in dir.list(followLinks: false)) {
        final name = p.basename(file.path);
        if (file is File && name != 'draft.json' && !used.contains(name)) {
          await file.delete();
        }
      }
    } on FileSystemException {
      // Stale attachments are retried on the next save.
    }
  });

  Future<List<DynamicDraft>> list() => _run(() async {
    final rows = <DynamicDraft>[];
    if (!_home.existsSync()) return rows;
    await for (final dir in _home.list(followLinks: false)) {
      final id = p.basename(dir.path);
      if (dir is! Directory || !_safe.hasMatch(id)) continue;
      try {
        final json = jsonDecode(
          await File(p.join(dir.path, 'draft.json')).readAsString(),
        );
        if (json['owner'] != owner) continue;
        final images = <PicModel>[];
        for (final item in json['pictures'] as List) {
          if (item['asset'] case final String name) {
            if (!_safe.hasMatch(p.basenameWithoutExtension(name)) ||
                p.basename(name) != name) {
              throw const FormatException('Invalid attachment');
            }
            images.add(FilePicModel(path: p.join(dir.path, name)));
          } else {
            images.add(OpusPicModel.fromJson(item));
          }
        }
        final draft = DynamicDraft(
          owner: owner,
          id: id,
          updated: DateTime.fromMillisecondsSinceEpoch(json['updated']),
          data: json['data'],
          images: images,
        );
        rows.add(draft..decodeItems());
      } on Object {
        // A damaged/interrupted record must not hide the other drafts.
        continue;
      }
    }
    return rows..sort((a, b) => b.updated.compareTo(a.updated));
  });

  Future<List<PicModel>> workingCopies(DynamicDraft draft) => _run(() async {
    if (draft.owner != owner) throw StateError('Draft account mismatch');
    final images = <PicModel>[];
    try {
      for (final image in draft.images) {
        if (image is FilePicModel) {
          final name = p.basename(image.path);
          if (p.dirname(image.path) != _folder(draft.id).path) {
            throw const FormatException('Invalid attachment');
          }
          final copy = await File(image.path).copy(
            p.join(
              temp ?? tmpDirPath,
              DynamicDraft.newId() + p.extension(name),
            ),
          );
          images.add(FilePicModel(path: copy.path));
          _assets[copy.path] = name;
        } else {
          images.add(image);
        }
      }
      return images;
    } catch (_) {
      await release(images);
      rethrow;
    }
  });

  Future<void> delete(String id) => _run(() async {
    final dir = _folder(id);
    if (dir.existsSync()) await dir.delete(recursive: true);
  });
}
