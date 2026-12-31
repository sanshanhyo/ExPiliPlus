import 'package:yuri/pages/common/filtered_page_footer.dart';
import 'package:yuri/router/mobile_page_route.dart';

import 'dart:async';

import 'package:yuri/common/skeleton/msg_feed_top.dart';
import 'package:yuri/common/widgets/dialog/dialog.dart';
import 'package:yuri/common/widgets/flutter/refresh_indicator.dart';
import 'package:yuri/common/widgets/glass_motion.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/common/widgets/glass_surface.dart';
import 'package:yuri/common/widgets/loading_widget/http_error.dart';
import 'package:yuri/common/widgets/media_library.dart';
import 'package:yuri/common/widgets/visual_effects.dart';
import 'package:yuri/http/loading_state.dart';
import 'package:yuri/models_new/follow/data.dart';
import 'package:yuri/models_new/follow/list.dart';
import 'package:yuri/pages/common/common_list_controller.dart';
import 'package:yuri/pages/fan/controller.dart';
import 'package:yuri/pages/follow/controller.dart';
import 'package:yuri/pages/follow/widgets/mobile_follow_content.dart';
import 'package:yuri/pages/follow/widgets/mobile_relation_item.dart';
import 'package:yuri/pages/follow_search/controller.dart';
import 'package:yuri/pages/member/widget/mobile_member_shell.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/num_utils.dart';
import 'package:yuri/utils/parse_int.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:yuri/utils/utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Only the two public mobile routes use this host. Contact pickers and
/// desktop panels keep their own selection and navigation semantics.
class MobileRelationsPage extends StatefulWidget {
  const MobileRelationsPage({super.key, required this.fansFirst});
  final bool fansFirst;

  @override
  State<MobileRelationsPage> createState() => _MobileRelationsPageState();
}

class _MobileRelationsPageState extends State<MobileRelationsPage>
    with SingleTickerProviderStateMixin {
  final _tag = Utils.generateRandomString(12);
  late final FollowController _following;
  late final FansController _fans;
  late final FollowSearchController _search;
  late final TabController _tabs;
  late final int? _followingCount, _fanCount;
  late final String? _name;
  Timer? _debounce;
  bool _searching = false;
  String _query = '';
  int _index = 0;

  @override
  void initState() {
    super.initState();
    final Map? args = Get.arguments;
    final params = Get.parameters;
    _followingCount = safeToInt(args?['following'] ?? params['following']);
    _fanCount = safeToInt(args?['followers'] ?? params['followers']);
    _following = Get.put(
      FollowController(
        _tag,
        targetMid: args?['mid'] == null ? safeToInt(params['mid']) : null,
      ),
      tag: _tag,
    );
    _name =
        args?['name'] ??
        (_following.isOwner ? Pref.userInfoCache?.uname : null);
    _fans = Get.put(
      FansController(false, targetMid: _following.mid),
      tag: _tag,
    );
    _search = Get.put(FollowSearchController(_following.mid), tag: _tag);
    _index = widget.fansFirst ? 1 : 0;
    _tabs = TabController(
      length: 2,
      initialIndex: _index,
      vsync: this,
      animationDuration: MobilePageRoute.tabDuration(context),
    )..addListener(_tabChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _tabs.dispose();
    super.dispose();
  }

  void _tabChanged() {
    if (_index == _tabs.index) return;
    _index = _tabs.index;
    _closeSearch();
  }

  void _closeSearch() {
    _debounce?.cancel();
    _search.focusNode.unfocus();
    _search.editController.clear();
    setState(() {
      _searching = false;
      _query = '';
    });
  }

  bool get _remote => _index == 0 && _following.isOwner;

  void _change(String text, {bool submit = false}) {
    _debounce?.cancel();
    final value = text.trim();
    if (submit) _search.focusNode.unfocus();
    if (_remote && value.isNotEmpty && !submit) {
      _debounce = Timer(const Duration(milliseconds: 260), () => _run(value));
    } else {
      _run(value);
    }
  }

  void _run(String value) {
    if (!mounted || !_searching) return;
    if (_remote && value.isNotEmpty) {
      if (_search.scrollController.hasClients) {
        _search.scrollController.jumpTo(0);
      }
      unawaited(_search.onRefresh());
    }
    setState(() => _query = value);
  }

  String get _hint {
    final l = context.l10n;
    if (_index == 1) return l.followFilterLoadedFans;
    return _following.isOwner
        ? l.followSearchFollowing
        : l.followFilterLoadedFollowing;
  }

  Widget _field() => TextField(
    key: const ValueKey('relations-search'),
    controller: _search.editController,
    focusNode: _search.focusNode,
    autofocus: true,
    textInputAction: TextInputAction.search,
    onChanged: _change,
    onSubmitted: (text) => _change(text, submit: true),
    decoration: glassInput(
      context,
      InputDecoration(
        hintText: _hint,
        isDense: true,
        contentPadding: const EdgeInsetsDirectional.only(
          start: 14,
          top: 10,
          bottom: 10,
        ),
        suffixIconConstraints: const BoxConstraints.tightFor(
          width: 40,
          height: 40,
        ),
        suffixIcon: IconButton(
          tooltip: context.l10n.commonClear,
          icon: const Icon(Icons.cancel_rounded, size: 18),
          onPressed: () {
            _search.editController.clear();
            _change('');
            _search.focusNode.requestFocus();
          },
        ),
      ),
      radius: 24,
    ),
  );

  void _remove(FollowItemModel item) {
    if (!_fans.isOwner) return;
    showConfirmDialog(
      actionType: ConfirmAction.delete,
      context: context,
      title: Text(
        context.l10n.followRemoveFollowerConfirm(item.uname ?? '${item.mid}'),
      ),
      onConfirm: () => _fans.onRemoveFan(item.mid),
    );
  }

  Widget _title() {
    if (_following.isOwner) return Text(_name ?? context.l10n.navigationMe);
    return Obx(
      () => Text(
        _following.name.value ?? 'UID ${_following.mid}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final showResults = _remote && _query.isNotEmpty;
    final effects = VisualEffects.of(context);
    return PopScope(
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _searching) _closeSearch();
      },
      child: Scaffold(
        appBar: LibraryAppBar(
          title: AnimatedSwitcher(
            duration: effects.duration(150),
            child: _searching ? _field() : _title(),
          ),
          leading: _searching
              ? IconButton(
                  onPressed: _closeSearch,
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                  tooltip: l.commonCancel,
                )
              : null,
          actions: [
            IconButton(
              tooltip: l.commonSearch,
              icon: const Icon(Icons.search_rounded),
              onPressed: () {
                if (_searching) {
                  _change(_search.editController.text, submit: true);
                } else {
                  setState(() => _searching = true);
                }
              },
            ),
            if (!_searching && _following.isOwner)
              glassPopupButton<VoidCallback>(
                onSelected: (action) => action(),
                icon: const Icon(Icons.more_horiz_rounded),
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: () => Get.toNamed('/blackListPage'),
                    child: Text(l.followBlockedUsers),
                  ),
                ],
              ),
            const SizedBox(width: 6),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(48),
            child: Obx(() {
              final followingCount = _following.tabs.isEmpty
                  ? _followingCount
                  : _following.tabs.first.count ?? _followingCount;
              final total = _fans.total.value;
              return MobileRelationTabs(
                controller: _tabs,
                following: followingCount,
                followers: _fans.loadingState.value.isSuccess
                    ? total
                    : _fanCount,
              );
            }),
          ),
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: TabBarView(
            controller: _tabs,
            children: [
              _RelationKeepAlive(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Offstage(
                      offstage: showResults,
                      child: MobileFollowContent(
                        controller: _following,
                        active: _index == 0 && !_searching,
                        query: _index == 0 && !_following.isOwner ? _query : '',
                      ),
                    ),
                    if (showResults)
                      _RelationList(
                        controller: _search,
                        isOwner: true,
                        isFans: false,
                        query: '',
                      ),
                  ],
                ),
              ),
              _RelationKeepAlive(
                child: _RelationList(
                  controller: _fans,
                  isOwner: _fans.isOwner,
                  isFans: true,
                  query: _index == 1 ? _query : '',
                  onRemoveFan: _fans.isOwner ? _remove : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MobileRelationTabs extends StatelessWidget {
  const MobileRelationTabs({
    super.key,
    required this.controller,
    this.following,
    this.followers,
    this.firstLabel,
    this.secondLabel,
  });

  final TabController controller;
  final int? following, followers;
  final String? firstLabel, secondLabel;

  @override
  Widget build(BuildContext context) {
    final effects = VisualEffects.of(context);
    final colors = ColorScheme.of(context);
    Widget tab(String label, int? count) => Tab(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          count == null
              ? label
              : '$label  ${NumUtils.numFormat(count, locale: Localizations.localeOf(context))}',
        ),
      ),
    );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: TabBar(
          controller: controller,
          labelPadding: const EdgeInsets.symmetric(horizontal: 8),
          labelStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
          unselectedLabelStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
          labelColor: colors.onSurface,
          unselectedLabelColor: colors.onSurfaceVariant,
          dividerHeight: 0,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          splashFactory: NoSplash.splashFactory,
          indicatorSize: TabBarIndicatorSize.tab,
          indicatorAnimation: effects.reduced
              ? TabIndicatorAnimation.linear
              : TabIndicatorAnimation.elastic,
          indicator: MobileProfileIndicator(
            // This header is always pinned. The two lists' independent scroll
            // offsets must not morph the capsule into a profile underline.
            const AlwaysStoppedAnimation<double>(1),
            colors.onSurface,
            !effects.blur || MediaQuery.highContrastOf(context),
          ),
          tabs: [
            tab(firstLabel ?? context.l10n.mineFollowing, following),
            tab(secondLabel ?? context.l10n.mineFollowers, followers),
          ],
        ),
      ),
    );
  }
}

class _RelationKeepAlive extends StatefulWidget {
  const _RelationKeepAlive({required this.child});
  final Widget child;

  @override
  State<_RelationKeepAlive> createState() => _RelationKeepAliveState();
}

class _RelationKeepAliveState extends State<_RelationKeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _RelationList extends StatefulWidget {
  const _RelationList({
    required this.controller,
    required this.isOwner,
    required this.isFans,
    required this.query,
    this.onRemoveFan,
  });
  final CommonListController<FollowData, FollowItemModel> controller;
  final bool isOwner, isFans;
  final String query;
  final ValueChanged<FollowItemModel>? onRemoveFan;

  @override
  State<_RelationList> createState() => _RelationListState();
}

class _RelationListState extends State<_RelationList> {
  bool _loadingMore = false;
  bool _retryMore = false;
  double _savedOffset = 0;
  @override
  void didUpdateWidget(_RelationList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query == widget.query) return;
    final scroll = widget.controller.scrollController;
    if (oldWidget.query.isEmpty && scroll.hasClients) {
      _savedOffset = scroll.offset;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !scroll.hasClients) return;
      scroll.jumpTo(
        (widget.query.isEmpty ? _savedOffset : 0.0).clamp(
          0,
          scroll.position.maxScrollExtent,
        ),
      );
    });
  }

  Future<void> _more() async {
    final c = widget.controller;
    if (c.isLoading || _loadingMore || c.isEnd) return;
    final page = c.page;
    setState(() => _loadingMore = true);
    await c.onLoadMore();
    if (!mounted) return;
    setState(() {
      _loadingMore = false;
      _retryMore = c.page == page && !c.isEnd;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final l = context.l10n;
    final query = widget.query.toLowerCase();
    return refreshIndicator(
      onRefresh: () {
        setState(() => _retryMore = false);
        return c.onRefresh();
      },
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (notification) {
          if (notification.depth == 0 &&
              notification.metrics.extentAfter < 220 &&
              query.isEmpty &&
              !_retryMore) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && widget.query.isEmpty) unawaited(_more());
            });
          }
          return false;
        },
        child: CustomScrollView(
          controller: c.scrollController,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            Obx(() {
              final state = c.loadingState.value;
              final items = state.dataOrNull;
              if (state is Loading) {
                return SliverList.builder(
                  itemCount: 8,
                  itemBuilder: (_, _) => const MsgFeedTopSkeleton(),
                );
              }
              if (state case Error(:final errMsg)) {
                return HttpError(errMsg: errMsg, onReload: c.onReload);
              }
              final visible = query.isEmpty
                  ? items
                  : items
                        ?.where(
                          (item) =>
                              item.mid.toString().contains(query) ||
                              item.uname?.toLowerCase().contains(query) == true,
                        )
                        .toList();
              return filteredPageFooter(
                c,
                SliverMainAxisGroup(
                  slivers: [
                    if (visible == null || visible.isEmpty)
                      HttpError(
                        scene: query.isNotEmpty || !widget.isFans
                            ? GlassScene.search
                            : null,
                        onReload: query.isEmpty && widget.isFans
                            ? c.onReload
                            : null,
                      )
                    else
                      SliverList.builder(
                        itemCount: visible.length,
                        itemBuilder: (_, index) {
                          final item = visible[index];
                          return MobileRelationItem(
                            key: ValueKey(item.mid),
                            item: item,
                            isFan: widget.isFans,
                            isOwner: widget.isOwner,
                            onRemoveFan: widget.onRemoveFan == null
                                ? null
                                : () => widget.onRemoveFan!(item),
                            onChanged: c.loadingState.refresh,
                          );
                        },
                      ),
                    if (!c.isEnd &&
                        !c.filteredPagePending &&
                        query.isEmpty &&
                        visible?.isNotEmpty == true)
                      SliverToBoxAdapter(
                        child: Center(
                          child: TextButton(
                            onPressed: _loadingMore ? null : _more,
                            child: _loadingMore
                                ? const GlassMotion.ring(size: 18)
                                : Text(
                                    _retryMore
                                        ? l.commonTapToRetry
                                        : l.commonSeeMore,
                                  ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }),
            SliverToBoxAdapter(
              child: SizedBox(
                height: MediaQuery.viewPaddingOf(context).bottom + 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
