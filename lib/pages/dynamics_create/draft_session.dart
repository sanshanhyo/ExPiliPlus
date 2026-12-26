part of 'view.dart';

enum _CloseChoice { save, discard }

class _DraftSession with WidgetsBindingObserver {
  _DraftSession(this.editor)
    : editConfig = editor.widget.editConfig,
      store = DynamicDraftStore(Accounts.main.mid);

  final _CreateDynPanelState editor;
  final DynamicDraftStore store;
  ({Object dynId, Object? repostDynId})? editConfig;
  String _id = DynamicDraft.newId();
  final _subscriptions = <StreamSubscription<dynamic>>[];
  Timer? _timer;
  bool _busy = false;
  bool _done = false;
  bool _restoring = false;
  bool _started = false;
  DynamicDraft? _opened;
  int _savesInFlight = 0;
  bool _reported = false;
  late String _initial;
  late String _last;

  void start() {
    _started = true;
    editor.imageList.value = List.of(editor.imageList);
    _initial = _last = _capture().fingerprint;
    WidgetsBinding.instance.addObserver(this);
    Accounts.mainRevision.addListener(_accountChanged);
    editor.editController.addListener(_changed);
    editor._titleEditCtr.addListener(_changed);
    _subscriptions.addAll([
      editor.imageList.listen((_) => _changed()),
      editor._topic.listen((_) => _changed()),
      editor._reserveCard.listen((_) => _changed()),
      editor._publishTime.listen((_) => _changed()),
      editor._isPrivate.listen((_) => _changed()),
      editor._replyOption.listen((_) => _changed()),
    ]);
  }

  bool get _sameOwner => store.owner == Accounts.main.mid;

  bool checkOwner() {
    if (_sameOwner) return true;
    if (editor.mounted) {
      SmartDialog.showToast(editor.context.l10n.feedDraftOwnerChanged);
    }
    return false;
  }

  void _accountChanged() {
    if (_sameOwner || _done || !editor.mounted) return;
    // Flush to the account that opened the editor, never the new account.
    unawaited(_save());
    editor.hidePanel();
    final route = ModalRoute.of(editor.context);
    if (route == null || !route.isActive) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route.isActive && !_sameOwner) route.navigator?.removeRoute(route);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _changed() {
    if (_done || _restoring || store.owner <= 0) return;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 500), () => unawaited(_save()));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(_save());
    }
  }

  DynamicDraft _capture() {
    final topic = editor._topic.value;
    final reserve = editor._reserveCard.value;
    return DynamicDraft(
      id: _id,
      owner: store.owner,
      images: List.of(editor.imageList),
      data: {
        'items': DynamicDraft.encodeItems(editor.editController.items),
        'title': editor._titleEditCtr.text,
        'private': editor._isPrivate.value,
        'reply': editor._replyOption.value.name,
        'scheduled': ?editor._publishTime.value?.millisecondsSinceEpoch,
        'dynId': ?editConfig?.dynId,
        'repost': ?editConfig?.repostDynId,
        if (topic != null) 'topic': {'id': topic.first, 'name': topic.second},
        if (reserve != null)
          'reserve': {
            'id': reserve.id,
            'title': reserve.title,
            'live_plan_start_time': reserve.livePlanStartTime,
          },
      },
    );
  }

  bool get _hasContent =>
      editor.editController.text.trim().isNotEmpty ||
      editor._titleEditCtr.text.trim().isNotEmpty ||
      editor.imageList.isNotEmpty ||
      editor._topic.value != null ||
      editor._reserveCard.value != null;

  Future<bool> _save({bool commit = false}) async {
    _timer?.cancel();
    if (_done || store.owner <= 0 || _restoring) return true;
    final snapshot = _capture();
    final fingerprint = snapshot.fingerprint;
    final opened = _opened;
    if (opened != null && !_hasContent) return true;
    final remove = !_hasContent || (opened == null && fingerprint == _initial);
    if (_savesInFlight == 0 &&
        _last == fingerprint &&
        !(commit && opened != null)) {
      return true;
    }
    _savesInFlight++;
    try {
      if (remove) {
        await store.delete(snapshot.id);
      } else {
        await store.save(snapshot, keep: commit ? null : opened);
      }
      if (!_done && _id == snapshot.id) _last = fingerprint;
      _reported = false;
      return true;
    } catch (_) {
      if (editor.mounted && !_reported && !_done) {
        SmartDialog.showToast(editor.context.l10n.feedDraftSaveFailed);
        _reported = true;
      }
      return false;
    } finally {
      _savesInFlight--;
    }
  }

  Future<void> published() async {
    _done = true;
    _timer?.cancel();
    if (store.owner <= 0) return;
    try {
      await store.delete(_id);
    } catch (_) {
      if (editor.mounted) {
        SmartDialog.showToast(editor.context.l10n.feedDraftSaveFailed);
      }
    }
  }

  void dispose() {
    if (!_started) return;
    Accounts.mainRevision.removeListener(_accountChanged);
    WidgetsBinding.instance.removeObserver(this);
    editor.editController.removeListener(_changed);
    editor._titleEditCtr.removeListener(_changed);
    for (final sub in _subscriptions) {
      unawaited(sub.cancel());
    }
    final images = List<PicModel>.of(editor.imageList);
    final pending = _save(commit: true);
    _done = true;
    unawaited(pending.whenComplete(() => DynamicDraftStore.release(images)));
  }

  Future<void> close() async {
    if (_busy || _done || editor.isPublishing) return;
    _busy = true;
    try {
      editor.hidePanel();
      if (_sameOwner &&
          store.owner > 0 &&
          _hasContent &&
          _capture().fingerprint != _initial) {
        final result = await showGlassDialog<_CloseChoice>(
          context: editor.context,
          builder: (ctx) {
            final labels = ctx.l10n;
            return AlertDialog(
              title: Text(labels.feedSaveDraft),
              actions: [
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonal(
                    onPressed: () => Navigator.pop(ctx, _CloseChoice.save),
                    child: Text(labels.feedSaveDraft),
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: ColorScheme.of(ctx).error,
                    ),
                    onPressed: () => Navigator.pop(ctx, _CloseChoice.discard),
                    child: Text(labels.feedDiscardDraft),
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(labels.feedContinueEditing),
                  ),
                ),
              ],
            );
          },
        );
        if (!editor.mounted || result == null) return;
        if (result == _CloseChoice.discard) {
          _timer?.cancel();
          if (_opened case final original?) {
            await store.save(original);
          } else {
            await store.delete(_id);
          }
        } else if (!await _save(commit: true)) {
          return;
        }
      } else if (!await _save(commit: true)) {
        return;
      }
      _done = true;
      if (editor.mounted) Navigator.of(editor.context).pop();
    } catch (_) {
      if (editor.mounted) {
        SmartDialog.showToast(editor.context.l10n.feedDraftSaveFailed);
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> openList() async {
    if (_busy || _done || editor.isPublishing || !checkOwner()) return;
    if (store.owner <= 0) {
      SmartDialog.showToast(editor.context.l10n.commonLogin);
      return;
    }
    _busy = true;
    try {
      editor.hidePanel();
      if (!await _save()) return;
      final rows = await store.list();
      if (!editor.mounted || !checkOwner()) return;
      final selected = await showGlassSheet<DynamicDraft>(
        context: editor.context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (ctx) => _DraftList(
          rows: rows,
          owner: store.owner,
          remove: (row) async {
            await store.delete(row.id);
            if (!editor.mounted || _id != row.id) return;
            _reset();
          },
        ),
      );
      if (selected == null ||
          (selected.id == _id && _hasContent) ||
          !editor.mounted ||
          !checkOwner()) {
        return;
      }
      final copies = await store.workingCopies(selected);
      if (!editor.mounted || !checkOwner()) {
        await DynamicDraftStore.release(copies);
        return;
      }
      if (!await _save(commit: true) || !editor.mounted || !checkOwner()) {
        await DynamicDraftStore.release(copies);
        return;
      }
      _reset(selected, copies);
    } catch (_) {
      if (editor.mounted) {
        SmartDialog.showToast(editor.context.l10n.feedDraftUnavailable);
      }
    } finally {
      _busy = false;
    }
  }

  void _reset([DynamicDraft? row, List<PicModel> images = const []]) {
    final data = row?.data ?? const <String, dynamic>{};
    final topic = data['topic'];
    final scheduled = data['scheduled'];
    final title = data['title'] as String? ?? '';
    final reserve = data['reserve'];
    final previous = List<PicModel>.of(editor.imageList);
    _restoring = true;
    _timer?.cancel();
    try {
      _id = row?.id ?? DynamicDraft.newId();
      _opened = row;
      editConfig = data['dynId'] == null
          ? null
          : (dynId: data['dynId'] as Object, repostDynId: data['repost']);
      editor._isPrivate.value = data['private'] ?? false;
      editor._replyOption.value = ReplyOptionType.values.byName(
        data['reply'] ?? 'allow',
      );
      editor._publishTime.value = scheduled == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(scheduled);
      editor._reserveCard.value = reserve == null
          ? null
          : ReserveInfoData.fromJson(reserve);
      editor._topic.value = topic == null
          ? null
          : Pair(first: topic['id'], second: topic['name']);
      editor._titleEditCtr.text = title;
      editor._showTitle.value = title.isNotEmpty;
      editor.imageList.value = List.of(images);
      final controller = editor.editController;
      controller.items
        ..clear()
        ..addAll(row?.decodeItems() ?? const []);
      final text = controller.plainText;
      controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
      editor.enablePublish.value = text.trim().isNotEmpty || images.isNotEmpty;
      _initial = _last = _capture().fingerprint;
      editor._redrawDraft();
      unawaited(DynamicDraftStore.release(previous));
    } finally {
      _restoring = false;
    }
  }
}

class _DraftList extends StatefulWidget {
  const _DraftList({
    required this.rows,
    required this.owner,
    required this.remove,
  });
  final List<DynamicDraft> rows;
  final int owner;
  final Future<void> Function(DynamicDraft row) remove;
  @override
  State<_DraftList> createState() => _DraftListState();
}

class _DraftListState extends State<_DraftList> {
  bool _deleting = false;

  @override
  Widget build(BuildContext context) {
    final labels = context.l10n;
    return ValueListenableBuilder(
      valueListenable: Accounts.mainRevision,
      builder: (context, _, _) {
        if (Accounts.main.mid != widget.owner) {
          final route = ModalRoute.of(context);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (route != null && route.isActive) {
              route.navigator?.removeRoute(route);
            }
          });
          return const SizedBox.shrink();
        }
        return FractionallySizedBox(
          heightFactor: .75,
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: labels.commonClose,
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                    Expanded(
                      child: Text(
                        labels.feedDrafts,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
                Expanded(
                  child: widget.rows.isEmpty
                      ? Center(child: Text(labels.feedDraftEmpty))
                      : ListView.builder(
                          itemCount: widget.rows.length,
                          itemBuilder: (context, i) {
                            final row = widget.rows[i];
                            final title = row.data['title'] as String;
                            final text = row
                                .decodeItems()
                                .map((item) => item.rawText)
                                .join()
                                .trim();
                            final topic = row.data['topic']?['name'];
                            return ListTile(
                              leading: Icon(
                                row.images.isEmpty
                                    ? Icons.edit_note
                                    : Icons.photo_library_outlined,
                              ),
                              title: Text(
                                title.isNotEmpty
                                    ? title
                                    : text.isNotEmpty
                                    ? text
                                    : topic ??
                                          (row.images.isNotEmpty
                                              ? labels.commonImage
                                              : labels.feedLiveReservation),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                DateFormatUtils.longFormatD.format(row.updated),
                              ),
                              trailing: IconButton(
                                tooltip: labels.commonDelete,
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => _delete(row),
                              ),
                              onTap: () => Navigator.pop(context, row),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _delete(DynamicDraft row) async {
    if (_deleting || Accounts.main.mid != widget.owner) return;
    _deleting = true;
    try {
      final confirmed = await showConfirmDialog(
        context: context,
        actionType: ConfirmAction.delete,
        title: Text(context.l10n.feedDeleteDraft),
      );
      if (!confirmed || !mounted || Accounts.main.mid != widget.owner) return;
      await widget.remove(row);
      if (mounted) setState(() => widget.rows.remove(row));
    } catch (_) {
      if (mounted) SmartDialog.showToast(context.l10n.feedDraftSaveFailed);
    } finally {
      _deleting = false;
    }
  }
}
