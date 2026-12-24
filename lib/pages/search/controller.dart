import 'dart:async';

import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/search.dart';
import 'package:ex_piliplus/models/search/suggest.dart';
import 'package:ex_piliplus/models_new/search/search_rcmd/data.dart';
import 'package:ex_piliplus/models_new/search/search_trending/data.dart';
import 'package:ex_piliplus/utils/extension/get_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/string_ext.dart';
import 'package:ex_piliplus/utils/id_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ex_piliplus/utils/app_scheme.dart';

import 'package:get/get.dart';
import 'package:stream_transform/stream_transform.dart';

mixin DebounceStreamMixin<T> {
  final Duration duration = const Duration(milliseconds: 200);
  StreamController<T>? ctr;
  StreamSubscription<T>? _sub;
  void onValueChanged(T value);

  void subInit() {
    _sub = (ctr = StreamController<T>()).stream
        .debounce(duration, trailing: true)
        .listen(onValueChanged);
  }

  void subDispose() {
    _sub?.cancel();
    ctr?.close();
    _sub = null;
    ctr = null;
  }
}

abstract class DebounceStreamState<T extends StatefulWidget, S> extends State<T>
    with DebounceStreamMixin<S> {
  @override
  void dispose() {
    subDispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    subInit();
  }
}

class BaseSearchController extends GetxController {
  // Keep the legacy chronological list intact for desktop and JSON imports.
  static const pinnedKey = 'pinnedSearchTerms';
  static List<String> _words(Iterable<String> values) =>
      values.where((word) => word.trim().isNotEmpty).toSet().toList();

  final historyList = _words(
    List<String>.from(GStorage.historyWord.get('cacheList') ?? const []),
  ).obs;

  late final pinned = validPins(historyList).obs;

  static List<String> validPins(Iterable<String> words) {
    final stored = GStorage.historyWord.get(pinnedKey);
    if (stored is! List || stored.isEmpty) return [];
    final allowed = words.toSet();
    return stored.whereType<String>().where(allowed.contains).toSet().toList();
  }

  Future<void> replaceHistory(Iterable<String> values) async {
    final next = _words(values);
    final allowed = next.toSet();
    final kept = pinned.where(allowed.contains).toList();
    historyList.assignAll(next);
    pinned.assignAll(kept);
    final box = GStorage.historyWord;
    if (next.isEmpty) {
      await box.deleteAll(['cacheList', pinnedKey]);
    } else {
      await box.putAll({'cacheList': next, pinnedKey: kept});
    }
  }

  late final Rx<LoadingState<SearchTrendingData>> trendingState;

  final recordSearchHistory = Pref.recordSearchHistory.obs;
  final searchSuggestion = Pref.searchSuggestion;
  final enableTrending = Pref.enableTrending;
  final enableSearchRcmd = Pref.enableSearchRcmd;

  @override
  void onInit() {
    super.onInit();

    if (enableTrending) {
      trendingState = LoadingState<SearchTrendingData>.loading().obs;
      queryTrendingList();
    }
  }

  // 获取热搜关键词
  Future<void> queryTrendingList() async {
    trendingState.value = await SearchHttp.searchTrending(limit: 10);
  }
}

class SSearchController extends GetxController
    with DebounceStreamMixin<String> {
  SSearchController(this.tag);
  final String tag;

  final searchFocusNode = FocusNode();
  final controller = TextEditingController();
  final _baseCtr = Get.putOrFind(BaseSearchController.new);

  String? hintText;

  int initIndex = 0;

  // uid
  final RxBool showUidBtn = false.obs;

  // history
  RxBool get recordSearchHistory => _baseCtr.recordSearchHistory;
  RxList<String> get historyList => _baseCtr.historyList;

  List<String> get orderedHistory {
    final pinned = _baseCtr.pinned.toSet();
    return [...pinned, ...historyList.where((word) => !pinned.contains(word))];
  }

  Set<String> get pinnedHistory => _baseCtr.pinned.toSet();

  bool isPinned(String word) => _baseCtr.pinned.contains(word);

  Future<void> togglePin(String word) async {
    if (!historyList.contains(word)) return;
    final pins = _baseCtr.pinned;
    if (!pins.remove(word)) pins.insert(0, word);
    await GStorage.historyWord.put(
      BaseSearchController.pinnedKey,
      pins.toList(),
    );
  }

  Future<void> replaceHistory(Iterable<String> values) =>
      _baseCtr.replaceHistory(values);

  Future<void> removeHistory(Set<String> selected) =>
      replaceHistory(historyList.where((word) => !selected.contains(word)));

  List<String> matchingHistory(String query, {int limit = 4}) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty || !recordSearchHistory.value || limit <= 0) return [];
    return orderedHistory
        .where((word) => word.toLowerCase().contains(needle))
        .take(limit)
        .toList(growable: false);
  }

  // suggestion
  bool get searchSuggestion => _baseCtr.searchSuggestion;
  late final RxList<SearchSuggestItem> searchSuggestList;
  int _suggestionGeneration = 0;

  // trending
  bool get enableTrending => _baseCtr.enableTrending;
  Rx<LoadingState<SearchTrendingData>> get trendingState =>
      _baseCtr.trendingState;

  // rcmd
  bool get enableSearchRcmd => _baseCtr.enableSearchRcmd;
  late final Rx<LoadingState<SearchRcmdData>> recommendData;

  Future<void> Function() get queryTrendingList => _baseCtr.queryTrendingList;

  @override
  void onInit() {
    super.onInit();
    final params = Get.parameters;
    hintText = params['hintText'];
    final text = params['text'];
    if (text != null) {
      controller.text = text;
      validateUid();
    }

    if (searchSuggestion) {
      subInit();
      searchSuggestList = <SearchSuggestItem>[].obs;
      if (text != null) onValueChanged(text);
    }

    if (enableSearchRcmd) {
      recommendData = LoadingState<SearchRcmdData>.loading().obs;
      queryRecommendList();
    }
  }

  void validateUid() {
    showUidBtn.value = IdUtils.digitOnlyRegExp.hasMatch(controller.text);
  }

  void onChange(String value) {
    validateUid();
    _suggestionGeneration++;
    if (searchSuggestion) {
      ctr!.add(value);
      if (value.isEmpty) {
        searchSuggestList.clear();
      }
    }
  }

  void fillSuggestion(String term) {
    controller.value = TextEditingValue(
      text: term,
      selection: TextSelection.collapsed(offset: term.length),
    );
    onChange(term);
    searchFocusNode.requestFocus();
  }

  void onClear() {
    if (controller.value.text != '') {
      controller.clear();
      if (searchSuggestion) {
        _suggestionGeneration++;
        ctr?.add('');
        searchSuggestList.clear();
      }
      searchFocusNode.requestFocus();
      showUidBtn.value = false;
    } else {
      Get.back();
    }
  }

  // 搜索
  Future<void> submit() async {
    if (controller.text.isEmpty) {
      if (hintText.isNullOrEmpty) return;
      controller.text = hintText!;
      validateUid();
    }

    final text = controller.text;

    if (await PiliScheme.routePushFromUrl(text, selfHandle: true)) {
      return;
    }

    if (recordSearchHistory.value) {
      final index = historyList.indexOf(text);
      if (index != 0) {
        if (index != -1) historyList.removeAt(index);
        historyList.insert(0, text);
        GStorage.historyWord.put('cacheList', historyList);
      }
    }

    searchFocusNode.unfocus();
    Get.toNamed(
      '/searchResult',
      parameters: {'tag': tag, 'keyword': text},
      arguments: {'initIndex': initIndex, 'fromSearch': true},
    )?.then((val) {
      searchFocusNode.requestFocus();
      if (val is bool && val) {
        onValueChanged(text);
      }
    });
  }

  Future<void> queryRecommendList() async {
    recommendData.value = await SearchHttp.searchRecommend();
  }

  void onClickKeyword(String keyword, {bool clearSuggest = true}) {
    controller.text = keyword;
    validateUid();

    if (searchSuggestion) {
      _suggestionGeneration++;
      ctr?.add('');
      if (clearSuggest) searchSuggestList.clear();
    }
    submit();
  }

  @override
  Future<void> onValueChanged(String value) async {
    if (!searchSuggestion ||
        isClosed ||
        value.isEmpty ||
        value != controller.text) {
      return;
    }
    final generation = ++_suggestionGeneration;
    final res = await SearchHttp.searchSuggest(term: value);
    if (isClosed ||
        generation != _suggestionGeneration ||
        value != controller.text) {
      return;
    }
    if (res case Success(:final response)) {
      searchSuggestList.value = response.tag ?? [];
    } else {
      searchSuggestList.clear();
    }
  }

  void onLongSelect(String word) {
    unawaited(removeHistory({word}));
  }

  void onClearHistory() {
    showConfirmDialog(
      actionType: ConfirmAction.clear,
      context: Get.context!,
      title: Text(Get.context!.l10n.searchClearHistoryConfirm),
      onConfirm: () {
        unawaited(replaceHistory(const []));
      },
    );
  }

  @override
  void onClose() {
    _suggestionGeneration++;
    subDispose();
    searchFocusNode.dispose();
    controller.dispose();
    super.onClose();
  }
}
