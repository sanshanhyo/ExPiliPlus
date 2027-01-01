import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart' show getCrc32;
import 'package:hive_ce/hive.dart' show HiveError;

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;
import 'package:synchronized/synchronized.dart';

/// One local transaction per installation, before any Hive recovery or writes.
/// Only the original eight boxes are owned by the migration; external media
/// and unrelated files never enter an export or the private rollback journal.
abstract final class ReleaseUpgrade {
  static const _boxes = [
    'account',
    'historyword',
    'localcache',
    'reply',
    'setting',
    'userinfo',
    'video',
    'watchprogress',
  ];
  static final _files = {
    for (final box in _boxes) ...['$box.hive', '$box.hivec'],
  };
  static final _mutex = Lock();
  static File? _welcome;

  static bool get welcomePending => _welcome != null;

  static Future<void> acknowledgeWelcome() async {
    final file = _welcome;
    if (file == null) return;
    await file.writeAsString('seen', flush: true);
    _welcome = null;
  }

  /// [open] waits for all sibling opens and migration writes. No interactive
  /// UI is visible until the commit marker has been atomically installed.
  static Future<void> run(
    String support, {
    required Future<bool> Function(bool strict) open,
    required Future<void> Function() close,
  }) => _mutex.synchronized(() async {
    _welcome = null;
    final root = Directory(path.join(support, '.yuri-upgrade-2'));
    final hive = Directory(path.join(support, 'hive'));
    final done = File(path.join(root.path, 'committed'));
    final pending = Directory(path.join(root.path, 'pending'));
    final staging = Directory(path.join(root.path, 'staging'));
    await root.create(recursive: true);
    final guard = await File(path.join(root.path, 'migration.lock'))
        .open(mode: FileMode.append);
    try {
      await guard.lock(FileLock.exclusive);
      try {
        if (done.existsSync()) {
          await _discard(pending);
          await open(false);
          if (await done.readAsString() == 'welcome') _welcome = done;
          return;
        }

        if (staging.existsSync()) await staging.delete(recursive: true);
        final hashes = <String, String>{};
        await _withBoxLocks(hive, () async {
          if (pending.existsSync()) await _restore(hive, pending);
          for (final name in _files) {
            final original = File(path.join(hive.path, name));
            final type = FileSystemEntity.typeSync(
              original.path,
              followLinks: false,
            );
            if (type == FileSystemEntityType.notFound) continue;
            if (type != FileSystemEntityType.file) {
              throw FileSystemException('Unexpected Hive entry', original.path);
            }
            if (hashes.isEmpty) await staging.create();
            final copy = await original.copy(path.join(staging.path, name));
            final digest = await _hash(original);
            if (await _hash(copy) != digest) {
              throw const FileSystemException('Incomplete database snapshot');
            }
            hashes[name] = digest;
          }
          if (hashes.isNotEmpty) {
            await File(path.join(staging.path, 'manifest.json'))
                .writeAsString(jsonEncode(hashes), flush: true);
            // Only a complete, validated snapshot can be restored.
            await staging.rename(pending.path);
          }
        });
        final existing = pending.existsSync();
        try {
          bool upgraded;
          try {
            upgraded = await open(existing);
          } on HiveError catch (error) {
            if (!existing || !error.message.startsWith('Wrong checksum')) {
              rethrow;
            }
            await close();
            var repaired = false;
            await _withBoxLocks(hive, () async {
              repaired = await _recoverTornFrames(hive, pending, hashes);
            });
            if (!repaired) rethrow;
            // Re-read every frame and key via the registered Hive adapters.
            upgraded = await open(true);
          }
          if (existing) await _verifyUnchanged(hive, hashes);
          final welcome = existing && upgraded;
          final next = File(path.join(root.path, 'committing'));
          await next.writeAsString(welcome ? 'welcome' : 'seen', flush: true);
          await next.rename(done.path);
          if (welcome) _welcome = done;
        } catch (_) {
          await close();
          if (existing) {
            await _withBoxLocks(hive, () => _restore(hive, pending));
          }
          rethrow;
        }
        // A cleanup error after commit must never roll back newer data.
        await _discard(pending);
      } catch (_) {
        // Even a partial copy can contain login data. Clean it after ENOSPC.
        await _discard(staging);
        rethrow;
      }
    } finally {
      await guard.close();
    }
  });

  // Hive CE 2.x: little-endian length (including header and CRC), key +
  // payload, then CRC-32. A damaged length can mimic a partial tail, so
  // reject any suffix containing a later valid frame.
  static int? _tornOffset(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    int word(int at) => data.getUint32(at, Endian.little);
    bool valid(int at, int length) =>
        getCrc32(Uint8List.sublistView(bytes, at, at + length - 4)) ==
        word(at + length - 4);
    var at = 0;
    while (at < bytes.length) {
      final remaining = bytes.length - at;
      if (remaining < 4) return at == 0 ? null : at;
      final length = word(at);
      if (length < 10 || length > 32 * 1024 * 1024) return null;
      if (length > remaining) {
        if (at == 0 || remaining > 1024 * 1024) return null;
        if (remaining > 4 && bytes[at + 4] > 1) return null;
        // A complete last record with only its size word damaged can also
        // overrun EOF. Reconstruct that word in memory and check its CRC.
        if (remaining >= 10) {
          data.setUint32(at, remaining, Endian.little);
          if (valid(at, remaining)) return null;
          data.setUint32(at, length, Endian.little);
        }
        var budget = 4 * 1024 * 1024;
        for (var next = at + 1; next + 10 <= bytes.length; next++) {
          final size = word(next);
          if (size < 10 || size > bytes.length - next) continue;
          budget -= size;
          if (budget < 0 || valid(next, size)) return null;
        }
        return at;
      }
      if (!valid(at, length)) return null;
      at += length;
    }
    return null;
  }

  static Future<bool> _recoverTornFrames(
    Directory hive,
    Directory pending,
    Map<String, String> hashes,
  ) async {
    var repaired = false;
    for (final name in hashes.keys.where((key) => key.endsWith('.hive'))) {
      final source = File(path.join(pending.path, name));
      if (await source.length() > 32 * 1024 * 1024) continue;
      final offset = await Isolate.run(
        () => _tornOffset(source.readAsBytesSync()),
      );
      if (offset == null) continue;
      final live = File(path.join(hive.path, name));
      if (await _hash(live) != hashes[name]) {
        throw const FileSystemException('Database changed while recovering');
      }
      // Keep the unmodified source beyond journal retirement.
      final archive = Directory(path.join(pending.parent.path, 'originals'));
      await archive.create();
      final original = await source.copy(
        path.join(archive.path, '$name.${hashes[name]}'),
      );
      if (await _hash(original) != hashes[name]) {
        throw const FileSystemException('Incomplete recovery copy');
      }
      final next = File(path.join(pending.path, '$name.repaired'));
      await source.openRead(0, offset).pipe(next.openWrite());
      if (await next.length() != offset ||
          await _hash(next) !=
              (await sha256.bind(source.openRead(0, offset)).single)
                  .toString()) {
        throw const FileSystemException('Incomplete recovery prefix');
      }
      await next.rename(live.path);
      hashes[name] = await _hash(live);
      repaired = true;
    }
    return repaired;
  }

  static Future<String> _hash(File file) async =>
      (await sha256.bind(file.openRead()).single).toString();

  // Only settings may receive a new schema marker or normalized preferences.
  // Verify untouched databases before allowing later services to use them.
  static Future<void> _verifyUnchanged(
    Directory hive,
    Map<String, String> hashes,
  ) async {
    for (final box in _boxes) {
      if (box == 'setting') continue;
      final expected = hashes['$box.hive'] ?? hashes['$box.hivec'];
      if (expected == null) continue;
      final live = File(path.join(hive.path, '$box.hive'));
      final compacted = File(path.join(hive.path, '$box.hivec'));
      if (await _hash(live.existsSync() ? live : compacted) != expected) {
        throw const FileSystemException('Upgrade changed a protected database');
      }
    }
  }

  static Future<void> _withBoxLocks(
    Directory hive,
    Future<void> Function() action,
  ) async {
    final held = <RandomAccessFile>[];
    try {
      if (hive.existsSync()) {
        for (final box in _boxes) {
          final file = File(path.join(hive.path, '$box.lock'));
          if (!file.existsSync()) continue;
          final lock = await file.open(mode: FileMode.append);
          held.add(lock);
          await lock.lock(FileLock.exclusive);
        }
      }
      await action();
    } finally {
      for (final file in held) {
        await file.close();
      }
    }
  }

  static Future<void> _restore(Directory hive, Directory pending) async {
    final manifest = File(path.join(pending.path, 'manifest.json'));
    final hashes = Map<String, String>.from(
      jsonDecode(await manifest.readAsString()) as Map,
    );
    if (hashes.isEmpty || !hashes.keys.every(_files.contains)) {
      throw const FormatException('Invalid migration manifest');
    }
    // Same-volume renames need no second copy if the disk is full. A crash
    // partway through rollback leaves already restored files in hive.
    for (final entry in hashes.entries) {
      final backup = File(path.join(pending.path, entry.key));
      final live = File(path.join(hive.path, entry.key));
      if (await _hash(backup.existsSync() ? backup : live) != entry.value) {
        throw const FileSystemException(
          'Database snapshot verification failed',
        );
      }
    }
    for (final name in _files) {
      final backup = File(path.join(pending.path, name));
      final live = File(path.join(hive.path, name));
      if (hashes.containsKey(name)) {
        if (backup.existsSync()) await backup.rename(live.path);
      } else if (live.existsSync()) {
        // Hive may have promoted a .hivec or created a new empty box.
        await live.delete();
      }
    }
    final retired = await pending.rename(
      path.join(pending.parent.path, 'staging'),
    );
    await retired.delete(recursive: true);
  }

  static Future<void> _discard(Directory dir) async {
    try {
      if (dir.existsSync()) await dir.delete(recursive: true);
    } on FileSystemException {
      // Leftovers of a committed snapshot are retried on the next boot.
    }
  }
}
