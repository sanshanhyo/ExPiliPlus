/// Only sessions confirmed by the server are removed on a remote sign-out.
/// Identity must be checked again before deleting a row: the same user may
/// have logged in again while a different remote sign-out was in progress.
Future<({Set<T> removed, Map<T, String> failures})>
signOutAccounts<T extends Object>({
  required Iterable<T> selected,
  required bool Function(T) isCurrent,
  required Future<void> Function(Set<T>) removeLocal,
  Future<String?> Function(T)? revoke,
  required String failureMessage,
}) async {
  final ready = <T>{};
  final failures = <T, String>{};
  for (final account in selected.toSet()) {
    if (!isCurrent(account)) continue;
    if (revoke != null) {
      try {
        final error = await revoke(account);
        if (error != null) {
          failures[account] = error.isEmpty ? failureMessage : error;
          continue;
        }
      } catch (_) {
        // Do not surface raw transport exceptions or request credentials.
        failures[account] = failureMessage;
        continue;
      }
    }
    ready.add(account);
  }
  ready.removeWhere((account) => !isCurrent(account));
  if (ready.isNotEmpty) await removeLocal(ready);
  return (removed: ready, failures: failures);
}
