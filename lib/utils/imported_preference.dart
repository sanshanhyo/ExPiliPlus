import 'package:ex_piliplus/utils/storage.dart';

/// A hot-path preference can be updated immediately by the settings editor
/// and re-read lazily after a full restore. No global listener retains the
/// consumer, and no stale value can escape to a caller after an import.
final class ImportedPreference<T> {
  ImportedPreference(this._read);
  final T Function() _read;
  int _revision = -1;
  late T _value;

  T get value {
    if (_revision != GStorage.importRevision.value) value = _read();
    return _value;
  }

  set value(T next) {
    _value = next;
    _revision = GStorage.importRevision.value;
  }
}
