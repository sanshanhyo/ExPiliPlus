import 'dart:async';

import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:ex_piliplus/common/widgets/view_safe_area.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/search.dart';
import 'package:ex_piliplus/models/common/search/search_type.dart';
import 'package:ex_piliplus/models/search/suggest.dart';
import 'package:ex_piliplus/pages/search/controller.dart';
import 'package:ex_piliplus/pages/search/widgets/mobile_discovery.dart';
import 'package:ex_piliplus/pages/search_panel/all/controller.dart';
import 'package:ex_piliplus/pages/search_panel/article/controller.dart';
import 'package:ex_piliplus/pages/search_panel/user/controller.dart';
import 'package:ex_piliplus/pages/search_result/controller.dart';
import 'package:ex_piliplus/pages/search_result/panel.dart';
import 'package:ex_piliplus/router/mobile_page_route.dart';
import 'package:ex_piliplus/utils/app_scheme.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MobileSearchResults extends StatefulWidget {
  const MobileSearchResults({
    super.key,
    required this.keyword,
    required this.initialCategory,
    this.source,
    this.panelBuilder = buildSearchResultPanel,
  });
  final String keyword;
  final SearchType initialCategory;
  final SSearchController? source;
  final SearchResultPanelBuilder panelBuilder;
  @override
  State<MobileSearchResults> createState() => _MobileSearchResultsState();
}

class _MobileSearchResultsState extends State<MobileSearchResults>
    with SingleTickerProviderStateMixin {
  static const _categories = SearchType.actives;
  static int _nextTag = 0;
  late final _editor = TextEditingController(text: widget.keyword);
  final _focus = FocusNode();
  late final TabController _tabs;
  late SearchResultController _results;
  late String _tag;
  late int _active;
  bool _editing = false;
  Timer? _debounce;
  int _revision = 0;
  List<SearchSuggestItem> _suggestions = const [];

  @override
  void initState() {
    super.initState();
    final index = _categories.indexOf(widget.initialCategory);
    _active = index < 0 ? 0 : index;
    _tabs = TabController(
      animationDuration: MobilePageRoute.tabDuration(context),
      length: _categories.length,
      initialIndex: _active,
      vsync: this,
    )..addListener(_changeTab);
    _focus.addListener(_focusChanged);
    _startQuery(widget.keyword);
  }

  void _startQuery(String keyword) {
    _tag = 'mobile-results-${_nextTag++}';
    _results = Get.put(SearchResultController(keyword: keyword), tag: _tag);
  }

  void _release(String tag) {
    if (Get.isRegistered<SearchResultController>(tag: tag)) {
      Get.delete<SearchResultController>(tag: tag);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _tabs.dispose();
    _focus.dispose();
    _editor.dispose();
    _release(_tag);
    super.dispose();
  }

  void _changeTab() {
    if (_tabs.index == _active) return;
    setState(() => _active = _tabs.index);
    widget.source?.initIndex = _active;
  }

  void _focusChanged() {
    if (_focus.hasFocus) {
      setState(() => _editing = true);
      _suggest(_editor.text);
    } else {
      _debounce?.cancel();
      _revision++;
      setState(() {
        _editing = false;
        _suggestions = const [];
        _editor.text = _results.keyword;
      });
    }
  }

  void _suggest(String text) {
    _debounce?.cancel();
    final revision = ++_revision;
    setState(() => _suggestions = const []);
    if (!Pref.searchSuggestion || text.trim().isEmpty) return;
    _debounce = Timer(const Duration(milliseconds: 200), () async {
      final res = await SearchHttp.searchSuggest(term: text);
      if (!mounted ||
          revision != _revision ||
          !_editing ||
          _editor.text != text) {
        return;
      }
      if (res case Success(:final response)) {
        setState(
          () => _suggestions =
              response.tag
                  ?.where((item) => item.term?.isNotEmpty == true)
                  .toList() ??
              const [],
        );
      }
    });
  }

  void _fill(String term) {
    _editor.value = TextEditingValue(
      text: term,
      selection: TextSelection.collapsed(offset: term.length),
    );
    _focus.requestFocus();
    _suggest(term);
  }

  Future<void> _submit(String raw) async {
    final term = raw.trim();
    if (term.isEmpty) {
      _focus.requestFocus();
      return;
    }
    if (term == _results.keyword) {
      _focus.unfocus();
      return;
    }
    final revision = ++_revision;
    _debounce?.cancel();
    if (await PiliScheme.routePushFromUrl(term, selfHandle: true)) return;
    if (!mounted || revision != _revision) return;
    final source = widget.source;
    if (source != null && !source.isClosed) {
      source.controller.text = term;
      source.onChange(term);
    }
    if (Pref.recordSearchHistory) {
      final history = [term, ..._history.where((value) => value != term)];
      if (source != null && !source.isClosed) {
        unawaited(source.replaceHistory(history));
      } else if (Get.isRegistered<BaseSearchController>()) {
        unawaited(Get.find<BaseSearchController>().replaceHistory(history));
      } else {
        unawaited(GStorage.historyWord.put('cacheList', history));
      }
    }
    final oldTag = _tag;
    setState(() {
      _startQuery(term);
      _editor.text = term;
      _editing = false;
      _suggestions = const [];
    });
    _focus.unfocus();
    // Keep the previous controllers alive until their scroll views detach.
    WidgetsBinding.instance.addPostFrameCallback((_) => _release(oldTag));
  }

  List<String> get _history {
    final source = widget.source;
    if (source != null && !source.isClosed) return source.historyList.toList();
    if (Get.isRegistered<BaseSearchController>()) {
      return Get.find<BaseSearchController>().historyList.toList();
    }
    return List<String>.from(GStorage.historyWord.get('cacheList') ?? const []);
  }

  Widget _suggestionPane() {
    final query = _editor.text.toLowerCase().trim();
    final history = Pref.recordSearchHistory ? _history : const <String>[];
    final pins = history.isEmpty
        ? const <String>[]
        : BaseSearchController.validPins(history);
    final recent = {
      ...pins,
      ...history,
    }.where((term) => term.toLowerCase().contains(query)).take(4).toList();
    return Material(
      color: ColorScheme.of(context).surface,
      child: MobileSuggestions(
        query: query,
        history: recent,
        items: _suggestions
            .where((item) => !recent.contains(item.term))
            .toList(),
        onFill: _fill,
        onSelect: _submit,
      ),
    );
  }

  void _action() {
    final type = _categories[_active];
    final tag = type.name + _tag;
    void filter<C>(void Function(C value) open) {
      if (Get.isRegistered<C>(tag: tag)) open(Get.find<C>(tag: tag));
    }

    switch (type) {
      case SearchType.all:
        filter<SearchAllController>((c) => c.onShowFilterDialog(context));
      case SearchType.article:
        filter<SearchArticleController>((c) => c.onShowFilterDialog(context));
      case SearchType.bili_user:
        filter<SearchUserController>((c) => c.onShowFilterDialog(context));
      default:
        _results.refreshIndex.trigger(type.index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final colors = ColorScheme.of(context);
    final type = _categories[_active];
    final filter = type == .all || type == .article || type == .bili_user;
    return PopScope(
      canPop: !_editing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _focus.unfocus();
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        appBar: LibraryAppBar(
          leading: _editing
              ? IconButton(
                  onPressed: _focus.unfocus,
                  tooltip: l.commonCancel,
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                )
              : null,
          title: TextField(
            controller: _editor,
            focusNode: _focus,
            textInputAction: TextInputAction.search,
            onChanged: _suggest,
            onEditingComplete: () {},
            onSubmitted: _submit,
            decoration: glassInput(
              context,
              InputDecoration(
                isDense: true,
                hintText: l.commonSearch,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                prefixIconConstraints: const BoxConstraints.tightFor(
                  width: 42,
                  height: 42,
                ),
                prefixIcon: IconButton(
                  tooltip: l.commonSearch,
                  onPressed: () => _submit(_editor.text),
                  icon: const Icon(Icons.search_rounded, size: 22),
                ),
                suffixIconConstraints: const BoxConstraints.tightFor(
                  width: 40,
                  height: 40,
                ),
                suffixIcon: _editing && _editor.text.isNotEmpty
                    ? IconButton(
                        onPressed: () => _fill(''),
                        tooltip: l.commonClear,
                        icon: const Icon(Icons.cancel_rounded, size: 18),
                      )
                    : null,
              ),
              radius: 26,
            ),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: GlassSurface(
                radius: 24,
                level: GlassLevel.light,
                child: IconButton(
                  onPressed: _editing ? () => _submit(_editor.text) : _action,
                  tooltip: _editing
                      ? l.commonSearch
                      : filter
                      ? l.searchFilter
                      : l.commonRefresh,
                  icon: Icon(
                    _editing
                        ? Icons.arrow_forward_rounded
                        : filter
                        ? Icons.tune_rounded
                        : Icons.refresh_rounded,
                    size: 21,
                  ),
                ),
              ),
            ),
          ],
        ),
        body: ViewSafeArea(
          child: Stack(
            children: [
              ExcludeFocus(
                excluding: _editing,
                child: Column(
                  children: [
                    SizedBox(
                      height:
                          MediaQuery.textScalerOf(context)
                              .scale(15)
                              .clamp(16.0, 30.0) +
                          28,
                      width: double.infinity,
                      child: TabBar(
                        controller: _tabs,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        labelPadding: const EdgeInsets.symmetric(
                          horizontal: 13,
                        ),
                        isScrollable: true,
                        tabAlignment: TabAlignment.start,
                        overlayColor: const WidgetStatePropertyAll(
                          Colors.transparent,
                        ),
                        splashFactory: NoSplash.splashFactory,
                        labelColor: colors.onSurface,
                        unselectedLabelColor: colors.onSurfaceVariant,
                        labelStyle: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                        unselectedLabelStyle: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                        dividerHeight: 0,
                        indicatorAnimation:
                            MediaQuery.disableAnimationsOf(context)
                            ? TabIndicatorAnimation.linear
                            : TabIndicatorAnimation.elastic,
                        indicatorPadding: const EdgeInsets.symmetric(
                          vertical: 5,
                          horizontal: 1,
                        ),
                        indicatorSize: TabBarIndicatorSize.tab,
                        indicator: BoxDecoration(
                          color: colors.primary.withValues(alpha: .13),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: colors.primary.withValues(alpha: .16),
                            width: .7,
                          ),
                        ),
                        onTap: (i) {
                          if (!_tabs.indexIsChanging) {
                            _results.toTopIndex.trigger(_categories[i].index);
                          }
                        },
                        tabs: [
                          for (final category in _categories)
                            Obx(() {
                              final count = _results.count[category.index];
                              return Tab(
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(category.localizedLabel(l)),
                                    if (count >= 0) ...[
                                      const SizedBox(width: 4),
                                      Text(
                                        count > 99 ? '99+' : '$count',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                          fontFeatures: [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
                    Expanded(
                      child: KeyedSubtree(
                        key: ValueKey(_tag),
                        child: tabBarView(
                          controller: _tabs,
                          children: [
                            for (final category in _categories)
                              widget.panelBuilder(
                                category,
                                _results.keyword,
                                _tag,
                                desktop: false,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_editing)
                Positioned.fill(
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: MediaQuery.viewInsetsOf(context).bottom,
                    ),
                    child: _suggestionPane(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
