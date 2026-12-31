import 'dart:async';

import 'package:yuri/http/dynamics.dart';
import 'package:yuri/services/lua/lua_discovery.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/http/msg.dart';
import 'package:yuri/models/common/dynamic/dynamics_type.dart';
import 'package:yuri/models/dynamics/result.dart';
import 'package:yuri/pages/dynamics/desktop_dynamics_reading.dart';
import 'package:yuri/pages/dynamics/desktop_page_index.dart';
import 'package:yuri/pages/dynamics_tab/controller.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/desktop_browsing_preferences.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/extension/scroll_controller_ext.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

typedef DesktopDynamicsLoader =
    Future<LoadingState<DynamicsDataModel>> Function(
      int selectedMid,
      String? offset,
      Set<int> bannedMids,
    );

/// One desktop feed, optionally scoped to a followed author.
class DesktopDynamicsController extends DynamicsTabController {
  DesktopDynamicsController({
    this.loader,
    required super.bannedMids,
    required super.clearUnread,
    this.readingStore = const DesktopDynamicsReadingStore(),
    this.accountMid,
  }) : super(dynamicsType: DynamicsTabType.all);

  final DesktopDynamicsLoader? loader;
  final DesktopDynamicsReadingStore readingStore;
  final int Function()? accountMid;

  static DesktopPageIndex<DynamicItemModel> _newIndex() => DesktopPageIndex(
    idOf: (item) => item.idStr?.toString(),
    isBlocked: (item, blocked) => item.isByBlockedAuthor(blocked),
  );

  final _feedIndex = _newIndex();
  final desktopSelectedMid = (-1).obs;
  final desktopLoading = false.obs;
  final desktopError = RxnString();
  final desktopReadingMarker = RxnString();
  final desktopRestoreAnchor = Rxn<DesktopDynamicsAnchor>();
  final desktopNewUpdates = Rxn<DesktopDynamicsUpdate>();
  final desktopReadingScope = 0.obs;

  int get selectedMid => desktopSelectedMid.value;
  int _generation = 0;
  int? _pendingGeneration;
  Future<void>? _pending;
  bool _closed = false;
  bool _retryRefresh = true;
  bool desktopCursorStalled = false;
  int? _explicitRefreshGeneration;

  int get _accountMid => accountMid?.call() ?? Accounts.main.mid;
  int? _readingAccount;
  int? _readingAuthor;
  DesktopDynamicsReading? _reading;
  String? _displayedHead;
  DateTime? _lastUpdateCheck;
  bool _checkingUpdates = false;

  @override
  void onInit() {
    super.onInit();
    DesktopBrowsingPreferences.revision.addListener(
      _onReadingPreferencesChanged,
    );
  }

  void _onReadingPreferencesChanged() {
    if (!DesktopBrowsingPreferences.dynamicsReading) {
      desktopReadingMarker.value = null;
      cancelReadingRestore();
    }
    if (!DesktopBrowsingPreferences.dynamicsUpdates) {
      desktopNewUpdates.value = null;
    }
  }

  Set<int> _blockedAuthors(int mid) => mid == -1 ? bannedMids() : const <int>{};

  @override
  Future<LoadingState<DynamicsDataModel>> customGetData() =>
      _fetchPage(selectedMid, offset);

  Future<LoadingState<DynamicsDataModel>> _fetchPage(int mid, String? offset) {
    final banned = _blockedAuthors(mid);
    return LuaDiscovery.display(
      loader?.call(mid, offset, banned) ??
          DynamicsHttp.followDynamic(
            type: mid == -1 ? DynamicsTabType.all : DynamicsTabType.up,
            hostMid: mid == -1 ? null : mid,
            offset: offset,
            bannedMids: banned,
            // Count filtered pages against the feed's bounded prefetch budget.
            // Recursive HTTP refills otherwise bypass repeated-cursor detection.
            skipFilteredPages: false,
          ),
      'dynamics',
    );
  }

  Future<void> selectAuthor(int mid) {
    if (mid == selectedMid) return onReload();
    desktopSelectedMid.value = mid;
    return _refresh(clear: true);
  }

  void _openReadingScope({bool force = false}) {
    final account = _accountMid;
    final author = selectedMid;
    if (!force && _readingAccount == account && _readingAuthor == author) {
      return;
    }
    _readingAccount = account;
    _readingAuthor = author;
    _reading = account > 0 ? readingStore.read(account, author) : null;
    _displayedHead = null;
    _lastUpdateCheck = null;
    desktopNewUpdates.value = null;
    final anchor = DesktopBrowsingPreferences.dynamicsReading
        ? _reading?.anchor
        : null;
    desktopReadingMarker.value = anchor?.id;
    desktopRestoreAnchor.value = anchor;
    desktopReadingScope.value++;
  }

  void cancelReadingRestore() => desktopRestoreAnchor.value = null;

  void rememberReadingAnchor(DesktopDynamicsAnchor anchor) {
    final head = _displayedHead;
    if (head == null ||
        _readingAccount != _accountMid ||
        desktopRestoreAnchor.value != null) {
      return;
    }
    final previous = _reading;
    // Seeing the first post acknowledges it. A background update stays pending
    // until that batch is actually shown.
    final sawHead = anchor.id == head && anchor.scrollOffset <= 4;
    if (sawHead && desktopNewUpdates.value?.headId == head) {
      desktopNewUpdates.value = null;
    }
    final memoryEnabled = DesktopBrowsingPreferences.dynamicsReading;
    if (!memoryEnabled && !sawHead) return;
    final knownHead = sawHead ? head : (previous?.headId ?? head);
    final nextAnchor = memoryEnabled ? anchor : previous?.anchor;
    if (previous?.headId == knownHead &&
        previous?.anchor?.id == anchor.id &&
        (previous!.anchor!.offsetInCard - anchor.offsetInCard).abs() < 1 &&
        (previous.anchor!.scrollOffset - anchor.scrollOffset).abs() < 1) {
      return;
    }
    _saveReading(DesktopDynamicsReading(headId: knownHead, anchor: nextAnchor));
  }

  void _saveReading(DesktopDynamicsReading reading) {
    _reading = reading;
    final account = _readingAccount;
    final author = _readingAuthor;
    if (account == null || account <= 0 || author == null) return;
    unawaited(() async {
      try {
        await readingStore.write(account, author, reading);
      } catch (error) {
        Get.log('Could not save dynamics reading position: $error');
      }
    }());
  }

  Future<void> checkForNewUpdates({bool force = false}) async {
    final generation = _generation;
    final now = DateTime.now();
    final previousCheck = _lastUpdateCheck;
    if (_closed ||
        !DesktopBrowsingPreferences.dynamicsUpdates ||
        _checkingUpdates ||
        isLoading ||
        _displayedHead == null ||
        _readingAccount != _accountMid ||
        (_readingAccount ?? 0) <= 0 ||
        (!force &&
            previousCheck != null &&
            now.difference(previousCheck) < const Duration(minutes: 2))) {
      return;
    }
    _checkingUpdates = true;
    _lastUpdateCheck = now;
    try {
      final result = await _fetchPage(selectedMid, null);
      if (_closed ||
          generation != _generation ||
          _readingAccount != _accountMid) {
        return;
      }
      if (result case Success(:final response)) {
        // The update probe must never add IDs to the paginated feed.
        _checkHead(
          _newIndex().merge(
            null,
            response.items ?? [],
            _blockedAuthors(selectedMid),
          ),
        );
      }
    } catch (_) {
      // Checking for updates is optional and leaves the visible feed untouched.
    } finally {
      _checkingUpdates = false;
    }
  }

  static Iterable<String> _visibleIds(List<DynamicItemModel> items) =>
      LuaDiscovery.chronology(items)
          .where((item) => item.visible != false)
          .map((item) => item.idStr?.toString())
          .whereType<String>()
          .where((id) => id.isNotEmpty);

  void _checkHead(List<DynamicItemModel> items) {
    if (!DesktopBrowsingPreferences.dynamicsUpdates) return;
    final ids = _visibleIds(items).toList();
    final knownHead = _reading?.headId;
    if (knownHead == null || ids.isEmpty) return;
    final index = ids.indexOf(knownHead);
    if (index == 0) return;
    if (index < 0) {
      final oldId = BigInt.tryParse(knownHead);
      final newId = BigInt.tryParse(ids.first);
      // If the former head was deleted, an older post is not a new update.
      if (oldId != null && newId != null && newId <= oldId) return;
    }
    desktopNewUpdates.value = DesktopDynamicsUpdate(
      ids.first,
      count: index > 0 ? index : null,
    );
  }

  void _trackFirstPage(List<DynamicItemModel> items, int generation) {
    _displayedHead = _visibleIds(items).firstOrNull;
    _lastUpdateCheck = DateTime.now();
    final head = _displayedHead;
    if (_explicitRefreshGeneration == generation) {
      desktopReadingMarker.value = DesktopBrowsingPreferences.dynamicsReading
          ? _reading?.anchor?.id
          : null;
      desktopNewUpdates.value = null;
      scrollController.jumpToTop();
      if (head != null) {
        _saveReading(
          DesktopDynamicsReading(
            headId: head,
            anchor: DesktopBrowsingPreferences.dynamicsReading
                ? DesktopDynamicsAnchor(head, -12, 0)
                : _reading?.anchor,
          ),
        );
      }
    } else if (head != null && _reading == null) {
      _saveReading(
        DesktopDynamicsReading(
          headId: head,
          anchor: DesktopBrowsingPreferences.dynamicsReading
              ? DesktopDynamicsAnchor(head, -12, 0)
              : _reading?.anchor,
        ),
      );
    } else {
      _checkHead(items);
    }
    if (desktopReadingMarker.value == head &&
        (_reading?.anchor?.scrollOffset ?? 0) <= 4) {
      desktopReadingMarker.value = null;
    }
  }

  void _markRead() {
    if (selectedMid != -1) return;
    clearUnread();
  }

  Future<void> _refresh({bool clear = false}) async {
    _openReadingScope();
    final previousOffset = offset;
    final previousPage = page;
    final previousEnd = isEnd;
    final generation = ++_generation;
    if (clear) {
      scrollController.jumpToTop();
    } else {
      _explicitRefreshGeneration = generation;
      cancelReadingRestore();
    }
    offset = null;
    page = 1;
    isEnd = false;
    desktopError.value = null;
    if (clear || loadingState.value.dataOrNull == null) {
      _feedIndex.clear();
      loadingState.value = LoadingState<List<DynamicItemModel>?>.loading();
    }
    _markRead();
    await queryData();
    if (!clear && generation == _generation && desktopError.value != null) {
      offset = previousOffset;
      page = previousPage;
      isEnd = previousEnd;
    }
  }

  @override
  Future<void> onRefresh() => _refresh();

  @override
  Future<void> onReload() => _refresh();

  @override
  Future<void> onLoadMore() {
    if (desktopError.value != null) return Future.value();
    return queryData(false);
  }

  Future<void> desktopRetry() {
    if (desktopCursorStalled && desktopError.value == null) {
      isEnd = false;
      return offset == null ? onRefresh() : queryData(false);
    }
    desktopError.value = null;
    if (_retryRefresh && desktopRestoreAnchor.value != null) {
      return queryData();
    }
    return _retryRefresh ? onRefresh() : queryData(false);
  }

  @override
  Future<void> queryData([bool isRefresh = true]) async {
    _openReadingScope();
    final generation = _generation;
    while (_pending != null) {
      final pending = _pending!;
      if (_pendingGeneration == generation) return pending;
      await pending;
      if (_closed || generation != _generation) return;
    }
    if (_closed || generation != _generation || (!isRefresh && isEnd)) return;
    _pendingGeneration = generation;
    final pending = _fetch(isRefresh, generation);
    _pending = pending;
    try {
      await pending;
    } finally {
      if (identical(_pending, pending)) {
        _pending = null;
        _pendingGeneration = null;
      }
    }
  }

  Future<void> _fetch(bool isRefresh, int generation) async {
    isLoading = true;
    desktopLoading.value = true;
    desktopError.value = null;
    try {
      final res = await customGetData();
      if (_closed || generation != _generation) return;
      if (res case Success(:final response)) {
        final items = response.items ?? <DynamicItemModel>[];
        final previousOffset = offset;
        final nextOffset = response.offset;
        desktopCursorStalled =
            response.hasMore == true &&
            (nextOffset == null ||
                nextOffset.isEmpty ||
                nextOffset == previousOffset);
        // A stuck cursor stops automatic loading, but leaves the last valid
        // request available for a user-initiated retry.
        offset = desktopCursorStalled ? previousOffset : nextOffset;
        isEnd = response.hasMore != true || desktopCursorStalled;
        final previous = isRefresh ? null : loadingState.value.dataOrNull;
        final combined = _feedIndex.merge(
          previous,
          items,
          _blockedAuthors(selectedMid),
        );
        if (isEnd) _feedIndex.clear();
        if (isRefresh || (_displayedHead == null && combined.isNotEmpty)) {
          _trackFirstPage(combined, generation);
        }
        if (identical(previous, combined)) {
          // Success compares lists by identity. Publish even empty pages so
          // the desktop viewport can recheck its bounded prefetch budget.
          loadingState.refresh();
        } else {
          loadingState.value = Success(combined);
        }
        page++;
        _markRead();
      } else {
        _retryRefresh = isRefresh;
        _handleFailure(res.toString());
      }
    } catch (error) {
      if (!_closed && generation == _generation) {
        _retryRefresh = isRefresh;
        _handleFailure(error.toString());
      }
    } finally {
      isLoading = false;
      if (!_closed && generation == _generation) {
        desktopLoading.value = false;
      }
    }
  }

  void _handleFailure(String message) {
    desktopError.value = message;
    if (loadingState.value.dataOrNull == null) {
      loadingState.value = Error(message);
    }
  }

  void applyAuthorBlocks() {
    if (_closed || selectedMid != -1) return;
    final blocked = _blockedAuthors(selectedMid);
    if (blocked.isEmpty) return;
    // The pending update count may include an author who is now blocked.
    desktopNewUpdates.value = null;
    _lastUpdateCheck = null;
    final current = loadingState.value.dataOrNull;
    if (current == null) return;
    final kept = <DynamicItemModel>[];
    final removedIds = <String>{};
    for (final item in current) {
      if (item.isByBlockedAuthor(blocked)) {
        if (item.idStr?.toString() case final id?) removedIds.add(id);
      } else {
        kept.add(item);
      }
    }
    if (kept.length == current.length) return;
    if (removedIds.contains(desktopRestoreAnchor.value?.id)) {
      cancelReadingRestore();
    }
    if (removedIds.contains(desktopReadingMarker.value)) {
      desktopReadingMarker.value = null;
    }
    _displayedHead = _visibleIds(kept).firstOrNull;
    if (_reading case final reading?) {
      final anchor = reading.anchor;
      if (removedIds.contains(reading.headId) ||
          removedIds.contains(anchor?.id)) {
        _saveReading(
          DesktopDynamicsReading(
            headId: removedIds.contains(reading.headId)
                ? _displayedHead ?? reading.headId
                : reading.headId,
            anchor: removedIds.contains(anchor?.id) ? null : anchor,
          ),
        );
      }
    }
    _feedIndex.clear();
    loadingState.value = Success(kept);
  }

  @override
  void onBlock(int index) {
    if (selectedMid == -1) super.onBlock(index);
  }

  @override
  Future<void> onRemove(int index, dynamic dynamicId) async {
    final generation = _generation;
    final res = await MsgHttp.removeDynamic(dynIdStr: dynamicId);
    if (res.isSuccess) {
      if (!_closed && generation == _generation) {
        loadingState.value.dataOrNull?.removeWhere(
          (item) => item.idStr.toString() == dynamicId.toString(),
        );
        loadingState.refresh();
      }
      final context = Get.context;
      if (context != null && context.mounted) {
        SmartDialog.showToast(context.l10n.commonDeleteSucceeded);
      }
    } else {
      res.toast();
    }
  }

  @override
  void onChangeAccount(bool isLogin) {
    desktopSelectedMid.value = -1;
    _openReadingScope(force: true);
    _refresh(clear: true);
  }

  @override
  void onClose() {
    DesktopBrowsingPreferences.revision.removeListener(
      _onReadingPreferencesChanged,
    );
    _feedIndex.clear();
    _closed = true;
    _generation++;
    super.onClose();
  }
}
