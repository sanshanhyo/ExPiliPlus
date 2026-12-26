import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/http/constants.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/article/article_list/article.dart';
import 'package:ex_piliplus/models_new/article/article_list/list.dart';
import 'package:ex_piliplus/pages/article/view.dart';
import 'package:ex_piliplus/pages/article/widgets/reader_preferences.dart';
import 'package:ex_piliplus/pages/article_list/controller.dart';
import 'package:ex_piliplus/pages/video/widgets/mobile_video_details.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

String articleBookmark(ArticleListItemModel article) =>
    article.dynIdStr?.isNotEmpty == true
    ? 'opus:${article.dynIdStr}'
    : 'read:${article.id}';

ArticleListItemModel? lastReadArticle(
  List<ArticleListItemModel> articles,
  Map<String, double> history,
) {
  final byKey = {
    for (final article in articles) articleBookmark(article): article,
  };
  for (final key in history.keys.toList().reversed) {
    if (byKey[key] case final entry?) return entry;
  }
  return null;
}

class MobileCollection extends StatefulWidget {
  const MobileCollection({super.key, required this.controller});
  final ArticleListController controller;
  @override
  State<MobileCollection> createState() => _MobileCollectionState();
}

class _MobileCollectionState extends State<MobileCollection> {
  final _shelf = ReaderShelf();
  static const _key = 'reader.collection.grid';
  late bool _grid = GStorage.localCache.get(_key) == true;
  bool _reverse = false;
  ArticleListController get _controller => widget.controller;
  Future<void> _open(ArticleListItemModel article) async {
    final opus = article.dynIdStr?.isNotEmpty == true;
    if (!opus && article.id == null) return;
    await ArticlePage.toArticlePage(
      id: opus ? article.dynIdStr! : article.id.toString(),
      type: opus ? .opus : .read,
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    return Scaffold(
      body: Obx(() {
        final info = _controller.list.value;
        final state = _controller.loadingState.value;
        final items = state.dataOrNull ?? const <ArticleListItemModel>[];
        final history = _shelf.entries();
        final current = lastReadArticle(items, history);
        final cover = info?.imageUrl ?? '';
        return VideoCoverTint(
          cover: cover,
          child: Builder(
            builder: (context) {
              final tint = VideoCoverTint.edge(context);
              return refreshIndicator(
                onRefresh: _controller.onRefresh,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverAppBar(
                      pinned: true,
                      backgroundColor: tint,
                      surfaceTintColor: Colors.transparent,
                      scrolledUnderElevation: 0,
                      flexibleSpace: GlassSurface(
                        radius: 0,
                        color: tint,
                        level: GlassLevel.light,
                        child: const SizedBox.expand(),
                      ),
                      actions: [
                        IconButton(
                          tooltip: context.l10n.imageOpenInBrowser,
                          onPressed: () => PageUtils.inAppWebview(
                            '${HttpString.baseUrl}/read/mobile-readlist/rl${_controller.id}',
                          ),
                          icon: const Icon(Icons.open_in_browser_rounded),
                        ),
                      ],
                    ),
                    if (info != null)
                      SliverToBoxAdapter(
                        child: _header(
                          context,
                          tint,
                          info,
                          current,
                          items.firstOrNull,
                        ),
                      ),
                    if (state is Loading)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(child: GlassMotion.dots()),
                      )
                    else if (items.isEmpty)
                      HttpError(
                        errMsg: state is Error ? state.errMsg : null,
                        onReload: _controller.onReload,
                      )
                    else ...[
                      SliverToBoxAdapter(
                        child: SafeArea(
                          top: false,
                          bottom: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(18, 6, 8, 4),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    context.l10n.readerAll,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                IconButton(
                                  tooltip: _reverse
                                      ? context.l10n.commonAscendingOrder
                                      : context.l10n.commonDescendingOrder,
                                  onPressed: () =>
                                      setState(() => _reverse = !_reverse),
                                  icon: Icon(
                                    _reverse
                                        ? Icons.arrow_upward_rounded
                                        : Icons.arrow_downward_rounded,
                                  ),
                                ),
                                IconButton(
                                  tooltip: _grid
                                      ? context.l10n.readerList
                                      : context.l10n.readerGrid,
                                  onPressed: () {
                                    setState(() => _grid = !_grid);
                                    GStorage.localCache.put(_key, _grid);
                                  },
                                  icon: Icon(
                                    _grid
                                        ? Icons.view_list_rounded
                                        : Icons.grid_view_rounded,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      SliverSafeArea(
                        top: false,
                        minimum: const EdgeInsets.only(bottom: 24),
                        sliver: LibrarySliver(
                          layout: _grid ? .grid : .list,
                          itemCount: items.length,
                          itemBuilder: (context, index) {
                            final order = _reverse
                                ? items.length - index - 1
                                : index;
                            final article = items[order];
                            final progress = history[articleBookmark(article)];
                            final src = article.imageUrls?.firstOrNull;
                            final stats = article.stats;
                            return LibraryItem(
                              layout: _grid ? .grid : .list,
                              onTap: () => _open(article),
                              cover: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    if (src?.isNotEmpty == true)
                                      LayoutBuilder(
                                        builder: (context, b) =>
                                            NetworkImgLayer(
                                              src: src,
                                              width: b.maxWidth,
                                              height: b.maxHeight,
                                            ),
                                      )
                                    else
                                      ColoredBox(
                                        color: colors.surfaceContainerHigh,
                                        child: Center(
                                          child: Text(
                                            '${order + 1}'.padLeft(2, '0'),
                                            style: Theme.of(context)
                                                .textTheme
                                                .headlineMedium,
                                          ),
                                        ),
                                      ),
                                    if (progress != null)
                                      Positioned(
                                        left: 0,
                                        right: 0,
                                        bottom: 0,
                                        child: GlassProgress(
                                          value: progress,
                                          height: 3,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              title: Text(
                                article.title ?? '',
                                style: progress != null && progress >= .99
                                    ? TextStyle(color: colors.outline)
                                    : null,
                              ),
                              subtitle: article.summary?.isNotEmpty == true
                                  ? Text(article.summary!)
                                  : null,
                              detail: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (final (icon, value) in [
                                      (Icons.visibility_outlined, stats?.view),
                                      (Icons.thumb_up_outlined, stats?.like),
                                      (
                                        Icons.chat_bubble_outline_rounded,
                                        stats?.reply,
                                      ),
                                    ])
                                      if (value != null) ...[
                                        Icon(
                                          icon,
                                          size: 14,
                                          color: colors.onSurfaceVariant,
                                        ),
                                        const SizedBox(width: 3),
                                        Text(NumUtils.numFormat(value)),
                                        const SizedBox(width: 10),
                                      ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        );
      }),
    );
  }

  Widget _header(
    BuildContext context,
    Color tint,
    ArticleListInfo info,
    ArticleListItemModel? current,
    ArticleListItemModel? first,
  ) {
    final colors = ColorScheme.of(context);
    final l = context.l10n;
    final author = _controller.author;
    final article = current ?? first;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [tint, colors.surface],
        ),
      ),
      child: SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 14),
          child: Column(
            children: [
              Container(
                width: 127,
                height: 166,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: colors.surfaceContainerHigh,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .17),
                      blurRadius: 25,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: info.imageUrl?.isNotEmpty == true
                    ? NetworkImgLayer(
                        src: info.imageUrl,
                        width: 127,
                        height: 166,
                        borderRadius: BorderRadius.circular(14),
                      )
                    : Icon(
                        Icons.auto_stories_rounded,
                        size: 48,
                        color: colors.primary,
                      ),
              ),
              const SizedBox(height: 18),
              Text(
                info.name ?? '',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (author != null)
                TextButton(
                  onPressed: author.mid == null
                      ? null
                      : () => Get.toNamed('/member?mid=${author.mid}'),
                  child: Text(author.name ?? ''),
                ),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children:
                    [
                          if (info.articlesCount != null)
                            Text(
                              l.articleCount(
                                NumUtils.numFormat(info.articlesCount),
                              ),
                            ),
                          if (info.words != null)
                            Text(
                              l.articleWordCount(
                                NumUtils.numFormat(info.words),
                              ),
                            ),
                          if (info.read != null)
                            Text(
                              l.articleReadCount(NumUtils.numFormat(info.read)),
                            ),
                          if (info.updateTime != null)
                            Text(
                              l.articleUpdatedAt(
                                DateFormatUtils.dateFormat(info.updateTime),
                              ),
                            ),
                          if (info.id != null)
                            Text(l.articleCollectionId(info.id!)),
                        ]
                        .map(
                          (child) => DefaultTextStyle(
                            style: Theme.of(context).textTheme.bodySmall!
                                .copyWith(color: colors.onSurfaceVariant),
                            child: child,
                          ),
                        )
                        .toList(),
              ),
              if (article != null) ...[
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => _open(article),
                  icon: const Icon(Icons.menu_book_rounded, size: 19),
                  label: Text(
                    current == null ? l.readerStart : l.readerContinue,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
