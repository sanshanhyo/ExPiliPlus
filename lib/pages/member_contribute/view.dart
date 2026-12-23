import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/hit_test.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/models/common/member/contribute_type.dart';
import 'package:ex_piliplus/models_new/space/space/tab2.dart';
import 'package:ex_piliplus/pages/member_article/view.dart';
import 'package:ex_piliplus/pages/member_audio/view.dart';
import 'package:ex_piliplus/pages/member_comic/view.dart';
import 'package:ex_piliplus/pages/member_contribute/controller.dart';
import 'package:ex_piliplus/pages/member_opus/view.dart';
import 'package:ex_piliplus/pages/member_season_series/view.dart';
import 'package:ex_piliplus/pages/member_video/view.dart';
import 'package:ex_piliplus/utils/extension/get_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class MemberContribute extends StatefulWidget {
  const MemberContribute({
    super.key,
    this.heroTag,
    this.initialIndex,
    required this.mid,
  });

  final String? heroTag;
  final int? initialIndex;
  final int mid;

  @override
  State<MemberContribute> createState() => _MemberContributeState();
}

class _MemberContributeState extends State<MemberContribute>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  late final MemberContributeCtr _controller;

  @override
  void initState() {
    super.initState();
    _controller = Get.putOrFind(
      () => MemberContributeCtr(
        heroTag: widget.heroTag,
        initialIndex: widget.initialIndex,
      ),
      tag: widget.heroTag,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (PlatformUtils.isMobile) {
      final items = _controller.items!;
      if (items.length == 1) return _mobilePage(items.first, 0);
      return TabBarView(
        physics: const NeverScrollableScrollPhysics(),
        controller: _controller.tabController,
        children: [
          for (final (index, item) in items.indexed) _mobilePage(item, index),
        ],
      );
    }
    final theme = Theme.of(context);
    return _controller.tabs != null
        ? Column(
            crossAxisAlignment: .stretch,
            children: [
              HitTestWidget(
                child: TabBar(
                  overlayColor: const WidgetStatePropertyAll(
                    Colors.transparent,
                  ),
                  splashFactory: NoSplash.splashFactory,
                  padding: const .symmetric(horizontal: 8),
                  isScrollable: true,
                  tabs: _controller.tabs!,
                  tabAlignment: .start,
                  controller: _controller.tabController,
                  dividerHeight: 0,
                  indicatorWeight: 0,
                  indicatorPadding: const .symmetric(
                    horizontal: 3,
                    vertical: 8,
                  ),
                  indicator: BoxDecoration(
                    color: theme.colorScheme.secondaryContainer,
                    borderRadius: const BorderRadius.all(Radius.circular(20)),
                  ),
                  indicatorSize: .tab,
                  labelStyle:
                      TabBarTheme.of(
                        context,
                      ).labelStyle?.copyWith(fontSize: 14) ??
                      const TextStyle(fontSize: 14),
                  labelColor: theme.colorScheme.onSecondaryContainer,
                  unselectedLabelColor: theme.colorScheme.outline,
                ),
              ),
              Expanded(
                child: TabBarView(
                  physics: const NeverScrollableScrollPhysics(),
                  controller: _controller.tabController,
                  children: _controller.items!.map(_getPageFromType).toList(),
                ),
              ),
            ],
          )
        : _controller.items?.isNotEmpty == true
        ? _getPageFromType(_controller.items!.first)
        : scrollableError;
  }

  Widget _mobilePage(SpaceTab2Item item, int index) {
    Widget picker(int? count) => MemberUploadPicker(
      items: _controller.items!,
      index: index,
      count: count,
      onSelected: (selected) => _controller.tabController?.animateTo(selected),
    );
    final video = const {
      'video',
      'charging_video',
      'season_video',
      'series',
    }.contains(item.param);
    final page = _getPageFromType(item, categoryBuilder: video ? picker : null);
    return KeyedSubtree(
      key: PageStorageKey('member-upload-${widget.heroTag}-$index'),
      child: video
          ? page
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: picker(null),
                  ),
                ),
                Expanded(child: page),
              ],
            ),
    );
  }

  Widget _getPageFromType(
    SpaceTab2Item item, {
    Widget Function(int?)? categoryBuilder,
  }) {
    final isSingle = _controller.tabs == null;
    return switch (item.param) {
      'video' => MemberVideo(
        categoryBuilder: categoryBuilder,
        type: ContributeType.video,
        heroTag: widget.heroTag,
        mid: widget.mid,
        title: item.title,
        isSingle: isSingle,
      ),
      'charging_video' => MemberVideo(
        categoryBuilder: categoryBuilder,
        type: ContributeType.charging,
        heroTag: widget.heroTag,
        mid: widget.mid,
        title: item.title,
      ),
      'article' => MemberArticle(
        heroTag: widget.heroTag,
        mid: widget.mid,
      ),
      'opus' => MemberOpus(
        heroTag: widget.heroTag,
        mid: widget.mid,
        isSingle: isSingle,
      ),
      'audio' => MemberAudio(
        heroTag: widget.heroTag,
        mid: widget.mid,
      ),
      'comic' => MemberComic(
        heroTag: widget.heroTag,
        mid: widget.mid,
      ),
      'season_video' => MemberVideo(
        categoryBuilder: categoryBuilder,
        type: ContributeType.season,
        heroTag: widget.heroTag,
        mid: widget.mid,
        seasonId: item.seasonId,
        title: item.title,
      ),
      'series' => MemberVideo(
        categoryBuilder: categoryBuilder,
        type: ContributeType.series,
        heroTag: widget.heroTag,
        mid: widget.mid,
        seriesId: item.seriesId,
        title: item.title,
      ),
      'ugcSeason' => SeasonSeriesPage(
        mid: widget.mid,
        heroTag: widget.heroTag,
      ),
      _ => Center(child: Text(item.title!)),
    };
  }
}

class MemberUploadPicker extends StatelessWidget {
  const MemberUploadPicker({
    super.key,
    required this.items,
    required this.index,
    required this.count,
    required this.onSelected,
  });
  final List<SpaceTab2Item> items;
  final int index;
  final int? count;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    String title(SpaceTab2Item item) => item.title?.trim().isNotEmpty == true
        ? item.title!
        : item.param == 'video'
        ? context.l10n.commonVideos
        : context.l10n.memberTabUploads;
    final colors = ColorScheme.of(context);
    final label = SizedBox(
      height: 44,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              title(items[index]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                '$count',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
              ),
            ),
          ],
          if (items.length > 1)
            const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
        ],
      ),
    );
    if (items.length == 1) return label;
    return glassPopupButton<int>(
      position: PopupMenuPosition.under,
      onSelected: onSelected,
      padding: EdgeInsets.zero,
      itemBuilder: (context) => [
        for (final (i, item) in items.indexed)
          PopupMenuItem(
            value: i,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title(item),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (i == index)
                  Icon(Icons.check_rounded, size: 19, color: colors.primary),
              ],
            ),
          ),
      ],
      child: label,
    );
  }
}
