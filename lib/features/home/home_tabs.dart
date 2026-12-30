/// Keep the user's order, discarding obsolete or malformed persisted entries.
/// Never overwrite the saved configuration while reading it.
List<T> resolveHomeTabs<T>(Object? stored, List<T> defaults) {
  if (stored is! List) return defaults;
  final indices = <int>{
    for (final index in stored)
      if (index is int && index >= 0 && index < defaults.length) index,
  };
  return indices.isEmpty
      ? defaults
      : [for (final index in indices) defaults[index]];
}
