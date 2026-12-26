import 'package:ex_piliplus/pages/follow/mobile_relations.dart';
import 'package:ex_piliplus/common/widgets/mobile_author_follow.dart';
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/common/widgets/tap_region_surface.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/desktop_reply_toolbar.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/pages/article/widgets/reader_preferences.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/scroll_physics.dart'
    show clampingScrollPhysics;

import 'dart:math';

import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/badge.dart';
import 'package:ex_piliplus/common/widgets/custom_icon.dart';
import 'package:ex_piliplus/common/widgets/flutter/page/page_view.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/gesture/horizontal_drag_gesture_recognizer.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/sliver/sliver_to_box_adapter.dart';
import 'package:ex_piliplus/models/common/dynamic/article_type.dart';
import 'package:ex_piliplus/models/common/image_preview_type.dart';
import 'package:ex_piliplus/models/dynamics/article_content_model.dart'
    show Pic;
import 'package:ex_piliplus/models/dynamics/result.dart'
    show DynamicStat, Tribee;
import 'package:ex_piliplus/pages/article/controller.dart';
import 'package:ex_piliplus/pages/article/widgets/article_ops.dart';
import 'package:ex_piliplus/pages/article/widgets/html_render.dart';
import 'package:ex_piliplus/pages/article/widgets/opus_content.dart';
import 'package:ex_piliplus/common/widgets/sliver/sliver_reverse.dart';
import 'package:ex_piliplus/pages/article/widgets/sliver_to_box_adapter.dart';
import 'package:ex_piliplus/pages/common/dyn/common_dyn_page.dart';
import 'package:ex_piliplus/pages/dynamics_repost/view.dart';
import 'package:ex_piliplus/utils/app_scheme.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/extension/get_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/num_ext.dart';
import 'package:ex_piliplus/utils/grid.dart';
import 'package:ex_piliplus/utils/image_utils.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/reply_scheme_helper.dart';
import 'package:ex_piliplus/utils/share_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/utils/extension/scroll_controller_ext.dart';

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:material_ui/material_ui.dart' hide PageView;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:html/parser.dart' as parser;

part 'mobile_reader.dart';

class ArticlePage extends StatefulWidget {
  const ArticlePage({super.key});

  static Future<void>? toArticlePage({
    required String id,
    required ArticleType type,
    int? rootRpId,
    int? secondRpId,
    bool viewComment = false,
    bool off = false,
  }) {
    return Get.offOrToNamed(
      '/articlePage',
      arguments: {
        'id': id,
        'type': type,
        rootRpIdKey: ?rootRpId,
        secondRpIdKey: ?secondRpId,
        if (viewComment) 'viewComment': true,
      },
      off: off,
      preventDuplicates: false,
    );
  }

  @override
  State<ArticlePage> createState() => _ArticlePageState();
}

class _ArticlePageState extends CommonDynPageState<ArticlePage>
    with DynReplyLocateStateMixin {
  @override
  late final ArticleController controller;
  @override
  bool get isArticle => true;

  @override
  dynamic get arguments => {'id': controller.id};

  late final String _readingId;
  late final bool _initialReplies;
  UniqueKey? _centerKey;
  bool get reverse => _centerKey != null;

  @override
  void initState() {
    final args = Get.arguments;
    controller = Get.putOrFind(
      ArticleController.new,
      tag: (args['type']! as ArticleType).name + args['id']!,
    );
    _readingId = '${controller.type.name}:${controller.id}';
    _initialReplies =
        args.containsKey('viewComment') || controller.rootRpId != null;
    if (_initialReplies && !PlatformUtils.isMobile) {
      _centerKey = UniqueKey();
    }
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    if (PlatformUtils.isMobile) {
      return _MobileReader(
        owner: this,
        id: _readingId,
        initialReplies: _initialReplies,
      );
    }
    final child = Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: _buildAppBar(),
      body: Padding(
        padding: EdgeInsets.only(left: padding.left, right: padding.right),
        child: _buildPage(),
      ),
      floatingActionButtonLocation: floatingActionButtonLocation,
      bottomNavigationBar: desktopReplies && controller.showDynActionBar
          ? _buildBottom()
          : null,
      floatingActionButton: desktopReplies
          ? null
          : SlideTransition(
              position: fabAnimation,
              child: _buildBottom(),
            ),
    );
    return fabAnimWrapper(child: child);
  }

  Widget _buildPage() {
    double padding = max(maxWidth / 2 - Grid.smallCardWidth, 0);
    if (isPortrait) {
      return withDesktopComposer(
        Padding(
          padding: .symmetric(horizontal: padding),
          child: SelectionArea(
            child: CustomScrollView(
              primary: true,
              key: _centerKey,
              center: _centerKey,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                _buildContent(
                  maxWidth - this.padding.horizontal - 2 * padding - 24,
                ),
                SelectionContainer.disabled(
                  child: SliverToBoxAdapter(
                    child: Divider(
                      thickness: 8,
                      color: theme.dividerColor.withValues(alpha: 0.05),
                    ),
                  ),
                ),
                SelectionContainer.disabled(
                  key: _centerKey,
                  child: buildReplyHeader(),
                ),
                SelectionContainer.disabled(
                  child: Obx(() => replyList(controller.loadingState.value)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    _centerKey = null;
    padding = padding / 4;
    final flex = controller.ratio[0].toInt();
    final flex1 = controller.ratio[1].toInt();
    return Row(
      crossAxisAlignment: .start,
      children: [
        Expanded(
          flex: flex,
          child: SelectionArea(
            child: CustomScrollView(
              primary: true,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: .only(
                    left: padding,
                    bottom: this.padding.bottom + 100,
                  ),
                  sliver: _buildContent(
                    (maxWidth - this.padding.horizontal) *
                            flex /
                            (flex + flex1) -
                        padding -
                        32,
                  ),
                ),
              ],
            ),
          ),
        ),
        VerticalDivider(
          thickness: 8,
          color: theme.dividerColor.withValues(alpha: 0.05),
        ),
        Expanded(
          flex: flex1,
          child: Padding(
            padding: .only(right: padding),
            child: Scaffold(
              backgroundColor: Colors.transparent,
              resizeToAvoidBottomInset: false,
              body: withDesktopComposer(
                refreshIndicator(
                  onRefresh: controller.onRefresh,
                  child: CustomScrollView(
                    controller: desktopReplies
                        ? controller.scrollController
                        : null,
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      buildReplyHeader(),
                      Obx(() => replyList(controller.loadingState.value)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildContent(
    double maxWidth, {
    ReaderPreferences? reader,
    BuildContext? readingContext,
  }) => SliverPadding(
    padding: .symmetric(horizontal: reader?.margin ?? 12, vertical: 8),
    sliver: Obx(
      () {
        if (controller.isLoaded.value) {
          final Widget content;
          late final modules = controller.opusData?.modules;
          if (controller.opus != null) {
            // if (kDebugMode) debugPrint('json page');
            content = OpusContent(
              opus: controller.opus!,
              reader: reader,
              images: controller.images,
              maxWidth: maxWidth,

              opusId: controller.id,
              reverse: reverse,
            );
          } else if (modules?.moduleBlocked case final moduleBlocked?) {
            // if (kDebugMode) debugPrint('moduleBlocked');
            content = SliverToBoxAdapter(
              child: moduleBlockedItem(
                context,
                theme.colorScheme,
                moduleBlocked,
              ),
            );
          } else if (controller.articleData?.content != null) {
            if (controller.articleData?.type == 3) {
              // json
              content = ArticleOpus(
                reader: reader,
                reverse: reverse,
                ops: controller.articleData?.ops,
                maxWidth: maxWidth,
              );
              if (reader == null) return content;
            } else {
              final res = parser.parse(controller.articleData!.content!);
              if (res.body!.children.isEmpty) {
                content = SliverToBoxAdapter(
                  child: htmlRender(
                    reader: reader,
                    context: readingContext ?? context,
                    html: controller.articleData!.content!,
                    maxWidth: maxWidth,
                  ),
                );
              } else {
                content = SliverListReverse.separated(
                  reverse: reverse,
                  itemCount: res.body!.children.length,
                  itemBuilder: (context, index) {
                    return htmlRender(
                      reader: reader,
                      context: context,
                      element: res.body!.children[index],
                      maxWidth: maxWidth,
                    );
                  },
                  separatorBuilder: (_, _) =>
                      SizedBox(height: reader?.gap ?? 10),
                );
              }
            }
          } else {
            content = const SliverToBoxAdapter(child: Text('NULL'));
          }

          final isOpus = controller.type == .opus;

          return SliverMainAxisGroup(
            slivers: [
              if (isOpus)
                if (modules?.moduleTop?.display?.album?.pics case final pics?
                    when pics.isNotEmpty)
                  SliverToBoxAdapter(child: _buildImageGallery(pics)),
              if (controller.summary.title != null)
                SliverToBoxWithVisibilityAdapter(
                  onVisibilityChanged: controller.showTitle.call,
                  child: Text(
                    controller.summary.title!,
                    style: reader == null
                        ? const TextStyle(fontSize: 17, fontWeight: .bold)
                        : TextStyle(
                            fontSize: reader.size + 7,
                            height: 1.32,
                            fontWeight: .bold,
                          ),
                  ),
                ),
              SliverToBoxAdapter(child: _buildAuthor(readingContext)),
              if (reader != null)
                SliverToBoxAdapter(
                  child: Obx(() {
                    final stats = controller.stats.value;
                    if (stats == null) return const SizedBox.shrink();
                    final theme = Theme.of(readingContext!);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Wrap(
                        spacing: 18,
                        runSpacing: 4,
                        children: [
                          for (final (icon, value) in [
                            (
                              Icons.chat_bubble_outline_rounded,
                              stats.comment?.count,
                            ),
                            (Icons.thumb_up_off_alt_rounded, stats.like?.count),
                            (Icons.star_border_rounded, stats.favorite?.count),
                          ])
                            if (value != null)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    icon,
                                    size: 15,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    NumUtils.numFormat(value),
                                    style: theme.textTheme.labelMedium,
                                  ),
                                ],
                              ),
                        ],
                      ),
                    );
                  }),
                ),
              if (isOpus) ...?modules?.moduleTribee?.items?.map(_buildTribee),
              if (isOpus && modules?.moduleCollection != null)
                SliverToBoxAdapter(
                  child: SelectionContainer.disabled(
                    child: opusCollection(
                      theme.colorScheme,
                      modules!.moduleCollection!,
                    ),
                  ),
                ),
              content,
            ],
          );
        }

        return const SliverToBoxAdapter();
      },
    ),
  );

  Widget _buildTribee(Tribee tribee) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const .only(bottom: 8),
        child: Material(
          borderRadius: Style.borderRadius6,
          color: colorScheme.onInverseSurface,
          child: InkWell(
            borderRadius: Style.borderRadius6,
            onTap: tribee.jumpUrl == null
                ? null
                : () => PiliScheme.routePushFromUrl(tribee.jumpUrl!),
            child: Padding(
              padding: const .symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  NetworkImgLayer(
                    src: tribee.faceUrl,
                    width: 30,
                    height: 30,
                    borderRadius: Style.borderRadius6,
                  ),
                  const SizedBox(width: 10),
                  Text('${tribee.name}${tribee.suffix ?? ''}'),
                  SizedBox(
                    height: 20,
                    child: VerticalDivider(
                      width: 20,
                      color: colorScheme.outline.withValues(alpha: .4),
                    ),
                  ),
                  Text(
                    '${tribee.dynCountText ?? ''} ${tribee.latestTimeText ?? ''}',
                    style: TextStyle(
                      fontSize: 13,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() => AppBar(
    title: Obx(() {
      if (controller.isLoaded.value && controller.showTitle.value) {
        return Text(controller.summary.title!);
      }
      return const SizedBox.shrink();
    }),
    actions: [
      const SizedBox(width: 4),
      if (!isPortrait) ratioWidget(maxWidth),
      IconButton(
        tooltip: context.l10n.imageOpenInBrowser,
        onPressed: () => PageUtils.inAppWebview(controller.url),
        icon: const Icon(Icons.open_in_browser_outlined, size: 19),
      ),
      _actions(),
      const SizedBox(width: 6),
    ],
  );
  Widget _actions() => glassPopupButton(
    icon: const Icon(Icons.more_vert, size: 19),
    itemBuilder: (BuildContext context) => <PopupMenuEntry>[
      PopupMenuItem(
        onTap: () => ShareUtils.shareText(controller.url),
        child: Row(
          spacing: 10,
          mainAxisSize: .min,
          children: [
            const Icon(Icons.share_outlined, size: 19),
            Text(context.l10n.commonShare),
          ],
        ),
      ),
      PopupMenuItem(
        onTap: () => Utils.copyText(controller.url),
        child: Row(
          spacing: 10,
          mainAxisSize: .min,
          children: [
            const Icon(Icons.copy_rounded, size: 19),
            Text(context.l10n.commonCopyLink),
          ],
        ),
      ),
      if (PlatformUtils.isMobile) ...[
        PopupMenuItem(
          onTap: () => PageUtils.inAppWebview(controller.url),
          child: Text(context.l10n.imageOpenInBrowser),
        ),
        if (controller.showDynActionBar && controller.stats.value != null)
          PopupMenuItem(
            onTap: () => _repost(context, controller.stats.value!.forward),
            child: Text(context.l10n.commonRepost),
          ),
      ],
      if (controller.commentType == 12 &&
          controller.stats.value != null &&
          controller.opusData?.modules.moduleBlocked == null)
        PopupMenuItem(
          onTap: () async {
            final summary = controller.summary;
            final shareTitle = context.l10n.articleShareTitle;
            try {
              if (summary.cover == null) {
                if (!await controller.getArticleInfo(true)) {
                  return;
                }
              }
              if (mounted) {
                PageUtils.pmShare(
                  this.context,
                  content: {
                    "id": controller.commentId,
                    "title": shareTitle,
                    "headline": summary.title!, // throw
                    "source": 6,
                    "thumb": summary.cover!,
                    "author": summary.author!.name,
                    "author_id": summary.author!.mid.toString(),
                  },
                );
              }
            } catch (e) {
              SmartDialog.showToast(e.toString());
            }
          },
          child: Row(
            spacing: 10,
            mainAxisSize: .min,
            children: [
              const Icon(Icons.forward_to_inbox, size: 19),
              Text(context.l10n.feedShareToMessages),
            ],
          ),
        ),
    ],
  );

  void _repost(BuildContext btnContext, DynamicStat? forward) {
    if (controller.opusData == null &&
        controller.articleData?.dynIdStr == null) {
      SmartDialog.showToast(
        'err: ${controller.id}',
      );
      return;
    }
    final summary = controller.summary;
    showGlassSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      enableDrag: !PlatformUtils.isMobile,
      isDismissible: !PlatformUtils.isMobile,
      builder: (context) => RepostPanel(
        item: controller.opusData,
        dynIdStr: controller.articleData?.dynIdStr,
        pic: summary.cover,
        title: summary.title,
        uname: summary.author?.name,
        replyInfo: (
          oid: controller.oid,
          replyType: controller.replyType,
        ),
        mentionItem: summary.author?.mentionItem,
        onSuccess: () {
          if (forward != null) {
            int count = forward.count ?? 0;
            forward.count = count + 1;
            if (btnContext.mounted) {
              controller.stats.refresh();
            }
          }
        },
      ),
    );
  }

  Widget _buildBottom() {
    if (!controller.showDynActionBar) {
      return fabButton;
    }

    late final primary = theme.colorScheme.primary;
    late final outline = theme.colorScheme.outline;
    late final btnStyle = TextButton.styleFrom(
      tapTargetSize: .padded,
      padding: const .symmetric(horizontal: 15),
      foregroundColor: outline,
    );

    return Padding(
      padding: .only(left: padding.left, right: padding.right),
      child: Obx(() {
        final stats = controller.stats.value;

        final fab = Padding(
          padding: .only(
            right: kFloatingActionButtonMargin,
            bottom:
                kFloatingActionButtonMargin +
                (stats != null ? 0 : padding.bottom),
          ),
          child: replyButton,
        );

        if (stats == null) {
          if (desktopReplies) return const SizedBox.shrink();
          return Align(alignment: .bottomRight, child: fab);
        }

        Widget textIconButton({
          required IconData icon,
          required String text,
          required DynamicStat? stat,
          required VoidCallback onPressed,
          IconData? activatedIcon,
        }) {
          final bool status;
          final String count;
          if (stat != null) {
            status = stat.status ?? false;
            count = stat.count != null ? NumUtils.numFormat(stat.count) : text;
          } else {
            status = false;
            count = text;
          }
          final color = status ? primary : outline;
          return TextButton.icon(
            style: btnStyle,
            onPressed: onPressed,
            label: Text(count, style: TextStyle(color: color)),
            icon: Icon(status ? activatedIcon : icon, size: 16, color: color),
          );
        }

        return Column(
          mainAxisSize: .min,
          crossAxisAlignment: .end,
          children: [
            if (!desktopReplies) fab,
            Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(
                  top: BorderSide(
                    color: theme.colorScheme.outline.withValues(alpha: 0.08),
                  ),
                ),
              ),
              padding: .only(bottom: padding.bottom),
              child: Row(
                children: [
                  Expanded(
                    child: Builder(
                      builder: (btnContext) {
                        final forward = stats.forward;
                        return textIconButton(
                          text: context.l10n.feedRepostFeed,
                          icon: FontAwesomeIcons.shareFromSquare,
                          stat: forward,
                          onPressed: () {
                            _repost(btnContext, forward);
                          },
                        );
                      },
                    ),
                  ),
                  Expanded(
                    child: textIconButton(
                      text: context.l10n.commonShare,
                      icon: CustomIcons.share_node,
                      stat: null,
                      onPressed: () => ShareUtils.shareText(controller.url),
                    ),
                  ),
                  Expanded(
                    child: textIconButton(
                      icon: FontAwesomeIcons.star,
                      activatedIcon: FontAwesomeIcons.solidStar,
                      text: context.l10n.commonAddToFavorites,
                      stat: stats.favorite,
                      onPressed: controller.onFav,
                    ),
                  ),
                  Expanded(
                    child: textIconButton(
                      icon: FontAwesomeIcons.comment,
                      text: '评论',
                      stat: stats.comment,
                      onPressed: _jumpToComment,
                    ),
                  ),
                  Expanded(
                    child: textIconButton(
                      icon: FontAwesomeIcons.thumbsUp,
                      activatedIcon: FontAwesomeIcons.solidThumbsUp,
                      text: context.l10n.commonLike,
                      stat: stats.like,
                      onPressed: controller.onLike,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      }),
    );
  }

  Widget? _buildImageGallery(List<Pic> pics) {
    final length = pics.length;
    final first = pics.first;
    double height;
    if (first.height != null && first.width != null) {
      final ratio = first.height! / first.width!;
      height = min(maxWidth * ratio, maxHeight * 0.55);
    } else {
      height = maxHeight * 0.55;
    }
    return Stack(
      clipBehavior: .none,
      children: [
        Container(
          height: height,
          width: maxWidth,
          margin: const .only(bottom: 10),
          child: PageView<CustomHorizontalDragGestureRecognizer>.builder(
            physics: clampingScrollPhysics,
            horizontalDragGestureRecognizer:
                CustomHorizontalDragGestureRecognizer.new,
            onPageChanged: controller.topIndex.call,
            itemCount: length,
            itemBuilder: (context, index) {
              final pic = pics[index];
              int? memCacheWidth, memCacheHeight;
              if (pic.isLongPic ?? false) {
                memCacheWidth = maxWidth.cacheSize(context);
              } else if (pic.width != null && pic.height != null) {
                if (pic.width! > pic.height!) {
                  memCacheWidth = maxWidth.cacheSize(
                    context,
                  );
                } else {
                  memCacheHeight = height.cacheSize(
                    context,
                  );
                }
              }
              return GestureDetector(
                behavior: .opaque,
                onTap: () => PageUtils.imageView(
                  quality: 60,
                  imgList: pics.map((e) => SourceModel(url: e.url!)).toList(),
                  initialPage: index,
                ),
                child: Hero(
                  tag: pic.url!,
                  child: Stack(
                    clipBehavior: .none,
                    alignment: Alignment.center,
                    children: [
                      CachedNetworkImage(
                        height: height,
                        width: maxWidth,
                        gaplessPlayback: true,
                        memCacheWidth: memCacheWidth,
                        memCacheHeight: memCacheHeight,
                        fit: pic.isLongPic == true ? BoxFit.cover : null,
                        imageUrl: ImageUtils.thumbnailUrl(pic.url, 60),
                        fadeInDuration: const Duration(milliseconds: 120),
                        fadeOutDuration: const Duration(milliseconds: 120),
                        placeholder: (_, _) => const SizedBox.shrink(),
                      ),
                      if (pic.isLongPic == true)
                        PBadge(
                          right: 12,
                          bottom: 12,
                          text: context.l10n.commonLongImage,
                          type: .primary,
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        Obx(
          () => PBadge(
            top: 12,
            right: 12,
            type: .gray,
            text: '${controller.topIndex.value + 1}/$length',
          ),
        ),
      ],
    );
  }

  Widget? _buildAuthor(BuildContext? readingContext) {
    final theme = Theme.of(readingContext ?? context);
    final pubTime =
        controller.opusData?.modules.moduleAuthor?.pubTs ??
        controller.articleData?.publishTime;
    return Padding(
      padding: const .symmetric(vertical: 10),
      child: GestureDetector(
        onTap: () => Get.toNamed(
          '/member?mid=${controller.summary.author?.mid}',
        ),
        child: SelectionContainer.disabled(
          child: Row(
            spacing: 10,
            children: [
              NetworkImgLayer(
                width: 40,
                height: 40,
                type: .avatar,
                src: controller.summary.author?.face,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: .start,
                  children: [
                    Text(
                      controller.summary.author?.name ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: theme.textTheme.titleSmall!.fontSize,
                      ),
                    ),
                    if (pubTime != null)
                      Text(
                        DateFormatUtils.format(pubTime),
                        style: TextStyle(
                          color: theme.colorScheme.outline,
                          fontSize: theme.textTheme.labelSmall!.fontSize,
                        ),
                      ),
                  ],
                ),
              ),
              if (readingContext != null)
                if (controller.summary.author?.mid case final mid?
                    when mid > 0 && mid != Accounts.main.mid)
                  MobileAuthorFollow(key: ValueKey(mid), uid: mid),
            ],
          ),
        ),
      ),
    );
  }

  void _jumpToComment() {
    if (!isPortrait) return;
    if (_centerKey == null) {
      _centerKey = UniqueKey();
      setState(() {});
    } else {
      PrimaryScrollController.of(context).jumpToTop();
    }
  }

  @override
  Widget httpError({String? errMsg, VoidCallback? onReload}) {
    return ArticleSliverToBoxAdapter(
      child: HttpError(
        isSliver: false,
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    );
  }
}
