part of 'engine.dart';

final _digestPattern = RegExp(r'^[0-9a-f]{64}$');

/// One rollback slot, excluding grants, VM memory and private data.
final class _WorkshopBackup {
  const _WorkshopBackup(this.source, this.version, this.digest);

  final String source;
  final String version;
  final String digest;

  Map<String, String> store() => {
    'source': source,
    'version': version,
    'digest': digest,
  };

  static _WorkshopBackup? restore(Object? data) {
    if (data is! Map) return null;
    final source = data['source'];
    final digest = data['digest'];
    final version = data['version'];
    if (source is! String ||
        version is! String ||
        digest is! String ||
        source.length > luaRuntimeLimits['sourceBytes']! ||
        _hashScope(source) != digest)
      return null;
    return _WorkshopBackup(source, version, digest);
  }
}
