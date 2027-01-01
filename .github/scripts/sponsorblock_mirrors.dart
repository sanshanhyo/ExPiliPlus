import 'dart:convert';
import 'dart:io';

// Run independently in Actions without installing the Flutter SDK.
// ignore: avoid_relative_lib_imports
import '../../lib/http/sponsor_block_catalog.dart';

/// Read only the official public catalog and the documented health endpoint.
/// No video, login, submission, voting or identity data is part of this job.
Future<bool> available(String origin) async {
  try {
    // Official /api/ready verifies the node's database and business readiness.
    final text = await SponsorBlockCatalog.read('$origin/api/ready', 128);
    return text.trim() == 'OK';
  } catch (_) {
    return false;
  }
}

Future<void> main() async {
  final catalog = jsonDecode(
    await SponsorBlockCatalog.read(SponsorBlockCatalog.upstream, 128 * 1024),
  );
  final servers = SponsorBlockCatalog.select(catalog);
  final live = <String>[];
  for (var i = 0; i < servers.length; i += 4) {
    final batch = servers.skip(i).take(4).toList();
    final checks = await Future.wait(batch.map(available));
    for (var j = 0; j < checks.length; j++) {
      if (checks[j]) live.add(batch[j]);
    }
  }
  // Don't replace the last working branch on a failed fetch or runner outage.
  if (live.isEmpty) throw StateError('No healthy reviewed servers');
  final now = DateTime.now().toUtc();
  final result = {
    'schemaVersion': 1,
    'checkedAt': now.millisecondsSinceEpoch ~/ 1000,
    'servers': live,
    'source': SponsorBlockCatalog.upstream,
  };
  SponsorBlockCatalog.parse(result, now);
  await File('mirrors.json').writeAsString('${jsonEncode(result)}\n');
  stdout.writeln('${live.length}/${servers.length} available');
}
