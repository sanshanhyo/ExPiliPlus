import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:ex_piliplus/common/assets.dart';
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/pages/search/widgets/mobile_history.dart';
import 'package:ex_piliplus/pages/search/widgets/mobile_search_header.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/search/suggest.dart';
import 'package:ex_piliplus/models_new/search/search_rcmd/data.dart';
import 'package:ex_piliplus/models_new/search/search_trending/list.dart';
import 'package:ex_piliplus/pages/search/controller.dart';
import 'package:ex_piliplus/pages/search/widgets/home_search_flight.dart';
import 'package:ex_piliplus/utils/color_utils.dart';
import 'package:ex_piliplus/utils/em.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/num_ext.dart';
import 'package:ex_piliplus/utils/image_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MobileSearchHome extends StatefulWidget {
  const MobileSearchHome({
    super.key,
    required this.search,
    required this.autofocus,
    required this.toggleRecording,
    required this.manageHistory,
    this.flight,
  });
  final SSearchController search;
  final bool autofocus;
  final VoidCallback toggleRecording, manageHistory;
  final HomeSearchFlight? flight;

  @override
  State<MobileSearchHome> createState() => _MobileSearchHomeState();
}

class _MobileSearchHomeState extends State<MobileSearchHome> {
  SSearchController get search => widget.search;
  late bool editing = widget.autofocus;
  @override
  void initState() {
    super.initState();
    search.searchFocusNode.addListener(_focusChanged);
  }

  @override
  void dispose() {
    search.searchFocusNode.removeListener(_focusChanged);
    super.dispose();
  }

  void _focusChanged() {
    final focused = search.searchFocusNode.hasFocus;
    if (mounted && editing != focused) setState(() => editing = focused);
  }

  void _leave() {
    search.searchFocusNode.unfocus();
    if (editing) setState(() => editing = false);
  }

  void _clear() {
    if (search.controller.text.isNotEmpty) search.onClear();
    _leave();
  }

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final effects = VisualEffects.of(context);
    final alpha = MediaQuery.highContrastOf(context) || !effects.glass
        ? 0.0
        : colors.brightness == Brightness.dark
        ? .22
        : .15;
    return PopScope(
      canPop: !editing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && editing) _leave();
      },
      child: Scaffold(
        backgroundColor: colors.surface,
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 276 + MediaQuery.viewPaddingOf(context).top,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(-.25, -.67),
                      radius: .82,
                      colors: [
                        colors.primary.withValues(alpha: alpha),
                        colors.primary.withValues(alpha: alpha * .48),
                        colors.primary.withValues(alpha: 0),
                      ],
                      stops: const [0, .48, 1],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              bottom: false,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    children: [
                      MobileSearchHeader(
                        search: search,
                        editing: editing,
                        autofocus: widget.autofocus,
                        leave: _leave,
                        clear: _clear,
                        flight: widget.flight,
                        toggleRecording: widget.toggleRecording,
                        manageHistory: widget.manageHistory,
                      ),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            bottom: MediaQuery.viewInsetsOf(context).bottom,
                          ),
                          child: AnimatedSwitcher(
                            duration: effects.duration(170),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeIn,
                            child: editing
                                ? ValueListenableBuilder(
                                    valueListenable: search.controller,
                                    builder: (context, value, _) =>
                                        _editing(context, value.text),
                                  )
                                : _discover(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _editing(BuildContext context, String query) {
    return Obx(() {
      final recording = search.recordSearchHistory.value;
      final recent = !recording
          ? const <String>[]
          : query.trim().isEmpty
          ? search.orderedHistory.take(5).toList(growable: false)
          : search.matchingHistory(query);
      final terms = !search.searchSuggestion || query.trim().isEmpty
          ? const <SearchSuggestItem>[]
          : search.searchSuggestList
                .where(
                  (item) =>
                      item.term?.isNotEmpty == true &&
                      !recent.contains(item.term),
                )
                .toList(growable: false);
      return MobileSuggestions(
        history: recent,
        query: query,
        items: terms,
        onFill: search.fillSuggestion,
        onSelect: (term) => search.onClickKeyword(term, clearSuggest: false),
      );
    });
  }

  Widget _discover(BuildContext context) {
    final l = context.l10n;
    return CustomScrollView(
      key: const PageStorageKey('search-discover'),
      primary: false,
      slivers: [
        MobileHistorySection(search: search),
        if (search.enableTrending) ...[
          _Section(
            title: l.searchTrendingChart,
            onTap: () => Get.toNamed('/searchTrending'),
            actions: [_ReloadButton(onRefresh: search.queryTrendingList)],
          ),
          Obx(() => _keywords(search.trendingState.value, ranked: true)),
        ],
        if (search.enableSearchRcmd) ...[
          _Section(
            title: l.searchDiscover,
            actions: [_ReloadButton(onRefresh: search.queryRecommendList)],
          ),
          Obx(() => _keywords(search.recommendData.value, ranked: false)),
        ],
        SliverToBoxAdapter(
          child: SizedBox(
            height: 24 + MediaQuery.viewPaddingOf(context).bottom,
          ),
        ),
      ],
    );
  }

  Widget _keywords(LoadingState<SearchRcmdData> state, {required bool ranked}) {
    return switch (state) {
      Success(:final response)
          when ranked && (response.list?.isNotEmpty ?? false) =>
        SliverToBoxAdapter(
          child: MobileTrendPreview(
            items: response.list!,
            onSelect: search.onClickKeyword,
            onMore: () => Get.toNamed('/searchTrending'),
          ),
        ),
      Success(:final response) => MobileSearchRanks(
        items: response.list ?? const [],
        ranked: ranked,
        onSelect: search.onClickKeyword,
      ),
      Error(:final errMsg) => HttpError(
        safeArea: false,
        errMsg: errMsg,
        onReload: ranked ? search.queryTrendingList : search.queryRecommendList,
      ),
      Loading() => linearLoading,
    };
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, this.onTap, required this.actions});
  final String title;
  final VoidCallback? onTap;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      if (onTap != null)
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 22,
                          semanticLabel: context.l10n.searchFullRanking,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          ...actions,
        ],
      ),
    ),
  );
}

class _ReloadButton extends StatefulWidget {
  const _ReloadButton({required this.onRefresh});
  final Future<void> Function() onRefresh;
  @override
  State<_ReloadButton> createState() => _ReloadButtonState();
}

class _ReloadButtonState extends State<_ReloadButton> {
  bool busy = false;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: context.l10n.commonRefresh,
    icon: busy
        ? const GlassMotion.ring()
        : const Icon(Icons.refresh_rounded, size: 21),
    onPressed: busy
        ? null
        : () async {
            setState(() => busy = true);
            try {
              await widget.onRefresh();
            } finally {
              if (mounted) setState(() => busy = false);
            }
          },
  );
}

class MobileSuggestions extends StatelessWidget {
  const MobileSuggestions({
    super.key,
    required this.items,
    required this.onSelect,
    required this.onFill,
    this.history = const [],
    this.query = '',
  });
  final List<SearchSuggestItem> items;
  final List<String> history;
  final String query;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onFill;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final emphasis = TextStyle(
      color: colors.primary,
      fontWeight: FontWeight.w700,
    );
    Widget line(String text, List<TextSpan> spans, IconData icon) => InkWell(
      onTap: () => onSelect(text),
      child: Padding(
        padding: const EdgeInsets.only(left: 14),
        child: Row(
          children: [
            Icon(icon, size: 19, color: colors.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
              child: Text.rich(
                TextSpan(children: spans),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              tooltip: context.l10n.searchFillText,
              onPressed: () => onFill(text),
              icon: const Icon(Icons.north_west_rounded, size: 18),
            ),
          ],
        ),
      ),
    );
    Widget group(String label, List<Widget> rows) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 14, 0, 9),
          child: Text(
            label,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        GlassSurface(
          level: GlassLevel.light,
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Material(
            type: MaterialType.transparency,
            child: Column(children: rows),
          ),
        ),
      ],
    );
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusScope.of(context).unfocus(),
      child: ListView(
        primary: false,
        padding: EdgeInsets.fromLTRB(
          14,
          0,
          14,
          16 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          if (history.isNotEmpty)
            group(context.l10n.searchRecentTerms, [
              for (final term in history)
                line(term, _highlight(term, emphasis), Icons.history_rounded),
            ]),
          if (items.isNotEmpty)
            group(context.l10n.searchSuggestionsTitle, [
              for (final item in items)
                line(
                  item.term!,
                  item.textRich.contains('<')
                      ? [
                          for (final part in Em.regTitle(item.textRich))
                            TextSpan(
                              text: part.text,
                              style: part.isEm ? emphasis : null,
                            ),
                        ]
                      : _highlight(Em.parseHtml(item.textRich), emphasis),
                  Icons.search_rounded,
                ),
            ]),
        ],
      ),
    );
  }

  List<TextSpan> _highlight(String term, TextStyle style) {
    final text = query.trim();
    if (text.isEmpty) return [TextSpan(text: term)];
    final result = <TextSpan>[];
    var start = 0;
    for (final m in RegExp(
      RegExp.escape(text),
      caseSensitive: false,
    ).allMatches(term)) {
      if (m.start > start) {
        result.add(TextSpan(text: term.substring(start, m.start)));
      }
      result.add(TextSpan(text: m.group(0), style: style));
      start = m.end;
    }
    if (start < term.length) result.add(TextSpan(text: term.substring(start)));
    return result;
  }
}

class MobileTrendPreview extends StatelessWidget {
  const MobileTrendPreview({
    super.key,
    required this.items,
    required this.onSelect,
    required this.onMore,
  });
  final List<SearchTrendingItemModel> items;
  final ValueChanged<String> onSelect;
  final VoidCallback onMore;
  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final visible = items.take(5).toList(growable: false);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GlassSurface(
        level: GlassLevel.heavy,
        radius: 22,
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              const SizedBox(height: 3),
              for (final (place, item) in visible.indexed)
                _KeywordRow(
                  item: item,
                  place: place,
                  ranked: true,
                  onSelect: onSelect,
                ),
              Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: colors.outlineVariant.withValues(alpha: .42),
              ),
              InkWell(
                onTap: onMore,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 46),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          context.l10n.searchFullRanking,
                          style: TextStyle(
                            color: colors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: colors.primary,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MobileSearchRanks extends StatelessWidget {
  const MobileSearchRanks({
    super.key,
    required this.items,
    required this.onSelect,
    this.pinned = 0,
    this.ranked = true,
  });
  final List<SearchTrendingItemModel> items;
  final ValueChanged<String> onSelect;
  final int pinned;
  final bool ranked;
  @override
  Widget build(BuildContext context) {
    return SliverList.builder(
      itemCount: items.length,
      itemBuilder: (context, index) => _KeywordRow(
        item: items[index],
        place: index - pinned,
        ranked: ranked,
        onSelect: onSelect,
      ),
    );
  }
}

class _KeywordRow extends StatelessWidget {
  const _KeywordRow({
    required this.item,
    required this.place,
    required this.ranked,
    required this.onSelect,
  });
  final SearchTrendingItemModel item;
  final int place;
  final bool ranked;
  final ValueChanged<String> onSelect;
  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    return InkWell(
      onTap: () => onSelect(item.keyword),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          children: [
            SizedBox(
              width: 33,
              child: !ranked
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: Icon(
                        Icons.search_rounded,
                        size: 18,
                        color: colors.outline,
                      ),
                    )
                  : place < 0
                  ? const Align(
                      alignment: Alignment.centerLeft,
                      child: Icon(
                        Icons.vertical_align_top_rounded,
                        color: Color(0xffe76756),
                        size: 20,
                      ),
                    )
                  : Text(
                      '${place + 1}',
                      style: TextStyle(
                        color: place >= 3
                            ? colors.onSurfaceVariant
                            : Color.lerp(
                                ColourUtils.index2Color(
                                  place,
                                  colors.onSurfaceVariant,
                                ),
                                colors.onSurface,
                                colors.brightness == Brightness.light
                                    ? .42
                                    : .19,
                              ),
                        fontWeight: place < 3
                            ? FontWeight.w800
                            : FontWeight.w500,
                        fontSize: 16,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
            ),
            Flexible(
              child: Text(
                item.showName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (item.icon?.isNotEmpty == true) ...[
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 56),
                child: CachedNetworkImage(
                  imageUrl: ImageUtils.thumbnailUrl(item.icon!),
                  height: 16,
                  memCacheHeight: 16.cacheSize(context),
                  placeholder: (_, _) => const SizedBox.shrink(),
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ] else if (item.showLiveIcon == true) ...[
              const SizedBox(width: 6),
              Image.asset(
                Assets.livingRect,
                width: 51,
                height: 16,
                cacheHeight: 16.cacheSize(context),
              ),
            ] else if (item.recommendReason?.isNotEmpty == true) ...[
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * .26,
                ),
                child: Text(
                  item.recommendReason!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
