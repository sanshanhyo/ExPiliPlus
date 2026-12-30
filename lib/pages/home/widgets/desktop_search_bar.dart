import 'package:yuri/common/widgets/glass_surface.dart';
import 'package:yuri/common/widgets/glass_motion.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:yuri/common/widgets/desktop_motion_surface.dart';
import 'package:yuri/common/widgets/dialog/dialog.dart';
import 'package:yuri/http/search.dart';
import 'package:yuri/models/common/account_type.dart';
import 'package:yuri/models/search/suggest.dart';
import 'package:yuri/models_new/search/search_trending/list.dart';
import 'package:yuri/pages/search/controller.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/accounts/account.dart';
import 'package:yuri/utils/app_scheme.dart';
import 'package:yuri/utils/desktop_shortcuts.dart';
import 'package:yuri/utils/em.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class DesktopSearchBar extends StatefulWidget {
  const DesktopSearchBar({
    super.key,
    this.hintText,
    this.controller,
    this.focusNode,
    this.keyword,
    this.onSearch,
    this.loadSuggestions,
    this.loadTrending,
  });

  final String? hintText;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? keyword;
  final Future<void> Function(String keyword)? onSearch;
  final Future<List<SearchSuggestItem>> Function(String term)? loadSuggestions;
  final Future<List<SearchTrendingItemModel>> Function()? loadTrending;

  static _DesktopSearchBarState? _focusedSearch;

  // The application's global Escape handler runs before the field shortcuts.
  // A composing IME must be able to handle Escape before the app navigates.
  static KeyEventResult? handleEscape() {
    final search = _focusedSearch;
    if (search == null || !search.mounted || !search._focusNode.hasFocus) {
      return null;
    }
    if (search._composing) return KeyEventResult.ignored;
    search._dismiss();
    return KeyEventResult.handled;
  }

  @override
  State<DesktopSearchBar> createState() => _DesktopSearchBarState();
}

class _DesktopSearchBarState extends State<DesktopSearchBar> {
  static const _historyLimit = 10;
  static const _trendingLimit = 8;
  static const _suggestionLimit = 8;
  static const _trendingMaxAge = Duration(minutes: 5);
  static const _suggestionDelay = Duration(milliseconds: 220);

  final _overlay = OverlayPortalController();
  final _tapRegion = Object();
  final _defaultController = TextEditingController();
  final _defaultFocusNode = FocusNode();
  final _choiceKeys = List.generate(
    _historyLimit + _trendingLimit,
    (_) => GlobalKey(),
  );

  TextEditingController get _controller =>
      widget.controller ?? _defaultController;
  FocusNode get _focusNode => widget.focusNode ?? _defaultFocusNode;

  Timer? _suggestionTimer;
  int _requestGeneration = 0;
  int _submission = 0;
  String? _submitting;
  bool _changingText = false;
  bool _loading = false;
  String _lastTerm = '';
  bool _wasComposing = false;
  int? _selectedIndex;
  List<_SearchChoice> _choices = const [];
  ({Account account, DateTime loadedAt, List<_SearchChoice> choices})?
  _trendingCache;

  String get _term => _controller.text.trim();
  bool get _composing {
    final range = _controller.value.composing;
    return range.isValid && !range.isCollapsed;
  }

  Account get _searchAccount =>
      Accounts.anonymousSearchAccount ?? Accounts.get(AccountType.recommend);

  @override
  void initState() {
    super.initState();
    if (widget.keyword case final keyword?) _setText(keyword);
    _lastTerm = _term;
    _wasComposing = _composing;
    _controller.addListener(_onTextChanged);
    _focusNode.addListener(_onFocusChanged);
    if (_focusNode.hasFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _focusNode.hasFocus) _onFocusChanged();
      });
    }
  }

  @override
  void didUpdateWidget(covariant DesktopSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldFocusNode = oldWidget.focusNode ?? _defaultFocusNode;
    final oldController = oldWidget.controller ?? _defaultController;
    if (!identical(_focusNode, oldFocusNode)) {
      oldFocusNode.removeListener(_onFocusChanged);
      _focusNode.addListener(_onFocusChanged);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _onFocusChanged();
      });
    }
    if (!identical(_controller, oldController)) {
      oldController.removeListener(_onTextChanged);
      _controller.addListener(_onTextChanged);
    }
    if (widget.keyword case final keyword?
        when keyword != oldWidget.keyword ||
            !identical(_controller, oldController)) {
      _setText(keyword);
    }
    if (_term != _lastTerm) {
      _lastTerm = _term;
      _wasComposing = _composing;
      if (_overlay.isShowing) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _overlay.isShowing) _refreshChoices();
        });
      }
    }
  }

  @override
  void dispose() {
    if (identical(DesktopSearchBar._focusedSearch, this)) {
      DesktopSearchBar._focusedSearch = null;
    }
    _invalidateRequests();
    _controller.removeListener(_onTextChanged);
    _focusNode.removeListener(_onFocusChanged);
    _defaultController.dispose();
    _defaultFocusNode.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (_focusNode.hasFocus) {
      DesktopSearchBar._focusedSearch = this;
      if (!_overlay.isShowing) _overlay.show();
      _refreshChoices();
    } else {
      if (identical(DesktopSearchBar._focusedSearch, this)) {
        DesktopSearchBar._focusedSearch = null;
      }
      _hideChoices();
    }
  }

  void _onTextChanged() {
    if (_changingText || (_term == _lastTerm && _composing == _wasComposing)) {
      return;
    }
    _lastTerm = _term;
    _wasComposing = _composing;
    if (!_focusNode.hasFocus) return;
    // The macOS IME can update its composition during layout. Only the
    // newest edit may update the overlay after the frame finishes.
    final binding = WidgetsBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      final generation = _invalidateRequests();
      binding.addPostFrameCallback((_) {
        if (mounted &&
            generation == _requestGeneration &&
            _focusNode.hasFocus) {
          _refreshChoices();
        }
      });
    } else {
      _refreshChoices();
    }
  }

  void _setText(String text) {
    _changingText = true;
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _changingText = false;
  }

  int _invalidateRequests() {
    _suggestionTimer?.cancel();
    _suggestionTimer = null;
    return ++_requestGeneration;
  }

  void _hideChoices() {
    _invalidateRequests();
    if (_overlay.isShowing) _overlay.hide();
    _choices = const [];
    _selectedIndex = null;
    _loading = false;
  }

  void _dismiss() {
    _hideChoices();
    _focusNode.unfocus();
  }

  bool _canShowResponse(int generation, String term, Account account) =>
      mounted &&
      _overlay.isShowing &&
      _focusNode.hasFocus &&
      generation == _requestGeneration &&
      _term == term &&
      identical(_searchAccount, account);

  List<String> _readHistory() {
    final cached = GStorage.historyWord.get('cacheList');
    return cached is List ? cached.whereType<String>().toList() : [];
  }

  void _syncLegacyHistory(List<String> history) {
    if (Get.isRegistered<BaseSearchController>()) {
      Get.find<BaseSearchController>().historyList.assignAll(history);
    }
  }

  List<_SearchChoice> _historyChoices() {
    if (Accounts.anonymousSearchAccount != null) return const [];
    return _readHistory()
        .where((word) => word.trim().isNotEmpty)
        .take(_historyLimit)
        .map((word) => _SearchChoice(word, word, _ChoiceKind.history))
        .toList();
  }

  void _refreshChoices() {
    final generation = _invalidateRequests();
    final term = _term;
    final account = _searchAccount;
    if (term.isEmpty) {
      final history = _historyChoices();
      final cache = _trendingCache;
      final useCache =
          cache != null &&
          identical(cache.account, account) &&
          DateTime.now().difference(cache.loadedAt) < _trendingMaxAge;
      final fetchTrending = Pref.enableTrending && !useCache;
      setState(() {
        _selectedIndex = null;
        _choices = [
          ...history,
          if (Pref.enableTrending && useCache) ...cache.choices,
        ];
        _loading = fetchTrending;
      });
      if (fetchTrending) unawaited(_loadTrending(generation, account));
      return;
    }

    setState(() {
      _selectedIndex = null;
      _choices = const [];
      _loading = false;
    });
    if (!_composing && Pref.searchSuggestion) {
      _suggestionTimer = Timer(
        _suggestionDelay,
        () => _loadSuggestions(term, generation, account),
      );
    }
  }

  Future<void> _loadTrending(int generation, Account account) async {
    List<SearchTrendingItemModel> items;
    try {
      final loader = widget.loadTrending;
      items = loader == null
          ? (await SearchHttp.searchTrending(limit: _trendingLimit))
                    .dataOrNull
                    ?.list ??
                []
          : await loader();
    } catch (_) {
      items = [];
    }
    if (!_canShowResponse(generation, '', account)) return;

    final words = items
        .where((item) => item.keyword.trim().isNotEmpty)
        .take(_trendingLimit)
        .map((item) {
          final keyword = item.keyword.trim();
          return _SearchChoice(
            keyword,
            item.showName.isEmpty ? keyword : item.showName,
            _ChoiceKind.trending,
          );
        })
        .toList();
    setState(() {
      if (words.isNotEmpty) {
        _trendingCache = (
          account: account,
          loadedAt: DateTime.now(),
          choices: words,
        );
      }
      _choices = [..._historyChoices(), ...words];
      _loading = false;
    });
  }

  Future<void> _loadSuggestions(
    String term,
    int generation,
    Account account,
  ) async {
    List<SearchSuggestItem> items;
    try {
      final loader = widget.loadSuggestions;
      items = loader == null
          ? (await SearchHttp.searchSuggest(term: term)).dataOrNull?.tag ?? []
          : await loader(term);
    } catch (_) {
      items = [];
    }
    if (!_canShowResponse(generation, term, account) ||
        !Pref.searchSuggestion) {
      return;
    }

    final seen = <String>{};
    final suggestions = <_SearchChoice>[];
    for (final item in items) {
      final keyword = item.term?.trim();
      if (keyword == null || keyword.isEmpty || !seen.add(keyword)) continue;
      suggestions.add(
        _SearchChoice(
          keyword,
          item.textRich.isEmpty ? keyword : item.textRich,
          _ChoiceKind.suggestion,
        ),
      );
      if (suggestions.length >= _suggestionLimit) break;
    }
    setState(() {
      _choices = suggestions;
      _selectedIndex = null;
    });
  }

  Future<void> _clearHistory() async {
    _dismiss();
    final confirmed = await showConfirmDialog(
      actionType: ConfirmAction.clear,
      context: context,
      title: Text(context.l10n.searchClearHistoryConfirm),
    );
    if (confirmed) {
      await GStorage.historyWord.delete('cacheList');
      _syncLegacyHistory([]);
    }
    if (mounted && ModalRoute.of(context)?.isCurrent != false) {
      _focusNode.requestFocus();
    }
  }

  void _clearQuery() {
    _controller.clear();
    _focusNode.requestFocus();
  }

  String? get _selectedKeyword {
    final index = _selectedIndex;
    return index == null ? null : _choices[index].query;
  }

  Future<void> _submit([String? choice]) async {
    final keyword = (choice ?? (_term.isEmpty ? widget.hintText ?? '' : _term))
        .trim();
    if (_composing || _submitting == keyword) return;
    if (keyword.isEmpty) {
      _focusNode.requestFocus();
      return;
    }

    final submission = ++_submission;
    _submitting = keyword;
    final recordHistory =
        Pref.recordSearchHistory && Accounts.anonymousSearchAccount == null;
    _setText(keyword);
    _lastTerm = keyword;
    _dismiss();
    try {
      if (await PiliScheme.routePushFromUrl(keyword, selfHandle: true)) return;
      if (!mounted ||
          submission != _submission ||
          ModalRoute.isCurrentOf(context) == false) {
        return;
      }

      if (recordHistory &&
          Pref.recordSearchHistory &&
          Accounts.anonymousSearchAccount == null) {
        final history = _readHistory();
        if (history.firstOrNull != keyword) {
          history
            ..removeWhere((word) => word == keyword)
            ..insert(0, keyword);
          unawaited(GStorage.historyWord.put('cacheList', history));
          _syncLegacyHistory(history);
        }
      }

      final onSearch = widget.onSearch;
      if (onSearch == null) {
        // Navigation completes only after the result route has been popped.
        // A retained home field must be ready as soon as it is visible again.
        unawaited(
          Get.toNamed<void>('/searchResult', parameters: {'keyword': keyword}),
        );
      } else {
        await onSearch(keyword);
      }
    } finally {
      if (submission == _submission) _submitting = null;
    }
  }

  void _moveSelection(int direction) {
    if (_choices.isEmpty) return;
    final index = _selectedIndex;
    final selected = index == null
        ? (direction > 0 ? 0 : _choices.length - 1)
        : (index + direction) % _choices.length;
    setState(() => _selectedIndex = selected);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final selectedContext = _choiceKeys[selected].currentContext;
      if (!mounted || _selectedIndex != selected || selectedContext == null) {
        return;
      }
      Scrollable.ensureVisible(
        selectedContext,
        alignmentPolicy: direction > 0
            ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
            : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    });
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (!_focusNode.hasFocus || _composing) return KeyEventResult.ignored;
    if (DesktopShortcut.escape.matches(event)) {
      _dismiss();
    } else if (_choices.isNotEmpty &&
        DesktopShortcut.down.matches(event, repeat: true, useDefault: true)) {
      _moveSelection(1);
    } else if (_choices.isNotEmpty &&
        DesktopShortcut.up.matches(event, repeat: true, useDefault: true)) {
      _moveSelection(-1);
    } else if (DesktopShortcut.enter.matches(event, useDefault: true)) {
      unawaited(_submit(_selectedKeyword));
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Widget _buildOverlay(BuildContext context, OverlayChildLayoutInfo layout) {
    if (_choices.isEmpty && !_loading) return const SizedBox.shrink();
    const screenMargin = 8.0;
    const gap = 6.0;
    final topLeft = MatrixUtils.transformPoint(
      layout.childPaintTransform,
      Offset.zero,
    );
    final bottomRight = MatrixUtils.transformPoint(
      layout.childPaintTransform,
      layout.childSize.bottomRight(Offset.zero),
    );
    final size = layout.overlaySize;
    final maxWidth = math.max(0.0, size.width - 2 * screenMargin);
    final width = math
        .max(270.0, bottomRight.dx - topLeft.dx)
        .clamp(0.0, maxWidth);
    final left = (bottomRight.dx - width).clamp(
      screenMargin,
      math.max(screenMargin, size.width - screenMargin - width),
    );
    final below = math.max(
      0.0,
      size.height - bottomRight.dy - gap - screenMargin,
    );
    final above = math.max(0.0, topLeft.dy - gap - screenMargin);
    final showBelow = below >= 160 || below >= above;
    final availableHeight = showBelow ? below : above;
    if (availableHeight == 0 || width == 0) return const SizedBox.shrink();

    return Positioned(
      left: left.toDouble(),
      width: width.toDouble(),
      top: showBelow ? bottomRight.dy + gap : null,
      bottom: showBelow ? null : size.height - topLeft.dy + gap,
      child: TextFieldTapRegion(
        groupId: _tapRegion,
        child: ExcludeFocus(
          child: DesktopMotionEntrance(
            alignment: showBelow ? Alignment.topRight : Alignment.bottomRight,
            child: Material(
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
              elevation: 7,
              shadowColor: Theme.of(context).colorScheme.shadow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant
                      .withValues(
                        alpha: 0.55,
                      ),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: math.min(410, availableHeight),
                ),
                child: _buildChoices(context),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildChoices(BuildContext context) {
    final historyCount = _choices.takeWhile((c) => c.kind == .history).length;
    final trending = _choices.skip(historyCount).firstOrNull?.kind == .trending;
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    return SingleChildScrollView(
      primary: false,
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (historyCount > 0) ...[
            Padding(
              padding: const EdgeInsets.only(left: 7),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.searchHistory,
                      style: textTheme.labelLarge,
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: _clearHistory,
                    child: Text(l10n.commonClear),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Wrap(
                spacing: 6,
                runSpacing: 5,
                children: [
                  for (var i = 0; i < historyCount; i++)
                    _buildChoice(context, i),
                ],
              ),
            ),
          ],
          if (trending) ...[
            if (historyCount > 0)
              const Divider(height: 21, indent: 6, endIndent: 6),
            Padding(
              padding: const EdgeInsets.fromLTRB(7, 4, 7, 5),
              child: Text(l10n.searchTrending, style: textTheme.labelLarge),
            ),
          ],
          for (var i = historyCount; i < _choices.length; i++)
            _buildChoice(
              context,
              i,
              rank: trending ? i - historyCount + 1 : null,
            ),
          if (_loading)
            Padding(
              padding: EdgeInsets.symmetric(
                vertical: historyCount == 0 ? 12 : 9,
              ),
              child: const Align(
                child: SizedBox.square(
                  dimension: 16,
                  child: GlassMotion.dots(),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildChoice(BuildContext context, int index, {int? rank}) {
    final choice = _choices[index];
    final scheme = Theme.of(context).colorScheme;
    final selected = _selectedIndex == index;
    final chip = choice.kind == .history;
    final radius = BorderRadius.circular(chip ? 16 : 8);
    final label = choice.kind == .suggestion
        ? Text.rich(
            TextSpan(
              children: [
                for (final part in Em.regTitle(choice.label))
                  TextSpan(
                    text: part.text,
                    style: part.isEm ? TextStyle(color: scheme.primary) : null,
                  ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          )
        : Text(choice.label, maxLines: 1, overflow: TextOverflow.ellipsis);
    return Semantics(
      key: _choiceKeys[index],
      button: true,
      selected: selected,
      child: Ink(
        decoration: BoxDecoration(
          color: selected
              ? scheme.secondaryContainer
              : chip
              ? scheme.surfaceContainerHighest
              : Colors.transparent,
          borderRadius: radius,
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: () => _submit(choice.query),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: chip ? 10 : 8,
              vertical: chip ? 6 : 8,
            ),
            child: chip
                ? label
                : Row(
                    children: [
                      SizedBox(
                        width: 23,
                        child: rank == null
                            ? Icon(
                                Icons.search,
                                size: 15,
                                color: scheme.outline,
                              )
                            : Text(
                                '$rank',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: rank <= 3
                                      ? scheme.primary
                                      : scheme.outline,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(child: label),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const border = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(18)),
      borderSide: BorderSide.none,
    );
    return Focus(
      canRequestFocus: false,
      onKeyEvent: _onKeyEvent,
      child: OverlayPortal.overlayChildLayoutBuilder(
        controller: _overlay,
        overlayChildBuilder: _buildOverlay,
        child: SizedBox(
          height: 36,
          child: TextField(
            groupId: _tapRegion,
            controller: _controller,
            focusNode: _focusNode,
            textInputAction: TextInputAction.search,
            maxLines: 1,
            style: theme.textTheme.bodyMedium,
            onTapOutside: (_) => _dismiss(),
            decoration: glassInput(
              context,
              InputDecoration(
                isDense: true,
                filled: true,
                fillColor: theme.colorScheme.onSecondaryContainer.withValues(
                  alpha: 0.05,
                ),
                hintText: widget.hintText?.isNotEmpty == true
                    ? widget.hintText
                    : context.l10n.commonSearch,
                hintStyle: TextStyle(color: theme.colorScheme.outline),
                border: border,
                enabledBorder: border,
                focusedBorder: border.copyWith(
                  borderSide: BorderSide(color: theme.colorScheme.primary),
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
                prefixIconConstraints: const BoxConstraints.tightFor(width: 36),
                prefixIcon: IconButton(
                  tooltip: context.l10n.commonSearch,
                  onPressed: _submit,
                  icon: const Icon(Icons.search_outlined, size: 20),
                  padding: EdgeInsets.zero,
                ),
                suffixIconConstraints: const BoxConstraints.tightFor(width: 36),
                suffixIcon: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _controller,
                  builder: (context, value, _) => value.text.isEmpty
                      ? IconButton(
                          tooltip: context.l10n.searchHistory,
                          onPressed: _focusNode.requestFocus,
                          icon: const Icon(Icons.history, size: 18),
                          padding: EdgeInsets.zero,
                        )
                      : IconButton(
                          tooltip: context.l10n.commonClear,
                          onPressed: _clearQuery,
                          icon: const Icon(Icons.close, size: 17),
                          padding: EdgeInsets.zero,
                        ),
                ),
              ),
              radius: 28,
            ),
            onSubmitted: (_) => _submit(_selectedKeyword),
          ),
        ),
      ),
    );
  }
}

enum _ChoiceKind { history, trending, suggestion }

class _SearchChoice {
  const _SearchChoice(this.query, this.label, this.kind);

  final String query;
  final String label;
  final _ChoiceKind kind;
}
