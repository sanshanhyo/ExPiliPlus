/// Captures identity and generation at the point a request is dispatched.
/// Identity alone misses A → B → A and a login replaced under the same MID.
final class AccountSession<T extends Object> {
  AccountSession.capture(this._readAccount, this._readRevision)
    : account = _readAccount(),
      _revision = _readRevision();

  final T Function() _readAccount;
  final Object Function() _readRevision;
  final T account;
  final Object _revision;

  bool get isCurrent =>
      identical(account, _readAccount()) && _revision == _readRevision();

  /// Check both before dispatch and after completion, including API errors
  /// represented as values. Recheck isCurrent after any further await.
  Future<R?> read<R extends Object>(Future<R> Function(T) fetch) async {
    if (!isCurrent) return null;
    final result = await fetch(account);
    return isCurrent ? result : null;
  }
}

/// Native cookie storage is shared across accounts. Keep writes in order even
/// when a switch happens after a platform operation has already begun.
final class SessionWriteQueue {
  Future<void> _tail = Future.value();

  Future<void> schedule<T extends Object>(
    AccountSession<T> session,
    Future<void> Function(T) write,
  ) {
    final task = _tail.then((_) async {
      if (session.isCurrent) await write(session.account);
    });
    // A failed platform call must not prevent a later logout from clearing it.
    _tail = task.catchError((Object _) {});
    return task;
  }
}
