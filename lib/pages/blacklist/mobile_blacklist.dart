import 'package:ex_piliplus/common/skeleton/msg_feed_top.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/follow/list.dart';
import 'package:ex_piliplus/pages/blacklist/controller.dart';
import 'package:ex_piliplus/pages/follow/mobile_relations.dart';
import 'package:ex_piliplus/pages/follow/widgets/mobile_relation_item.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MobileBlacklist extends StatefulWidget {
  const MobileBlacklist({
    super.key,
    required this.controller,
    required this.tabs,
    required this.add,
    required this.transfer,
  });
  final BlackListController controller;
  final TabController tabs;
  final VoidCallback add, transfer;
  @override
  State<MobileBlacklist> createState() => _MobileBlacklistState();
}

class _MobileBlacklistState extends State<MobileBlacklist> {
  final _text = TextEditingController();
  bool _search = false;
  String _query = '';
  late int _index = widget.tabs.index;
  BlackListController get c => widget.controller;
  @override
  void initState() {
    super.initState();
    _index = widget.tabs.index;
    widget.tabs.addListener(_changed);
  }

  void _changed() {
    if (_index == widget.tabs.index) return;
    _index = widget.tabs.index;
    _close();
  }

  void _close() {
    _text.clear();
    setState(() {
      _search = false;
      _query = '';
    });
  }

  @override
  void dispose() {
    widget.tabs.removeListener(_changed);
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return PopScope(
      canPop: !_search,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _search) _close();
      },
      child: Scaffold(
        appBar: LibraryAppBar(
          title: AnimatedSwitcher(
            duration: VisualEffects.of(context).duration(150),
            child: !_search
                ? Text(l.blacklistTitle(''))
                : TextField(
                    autofocus: true,
                    controller: _text,
                    textInputAction: TextInputAction.search,
                    onChanged: (v) =>
                        setState(() => _query = v.trim().toLowerCase()),
                    decoration: glassInput(
                      context,
                      InputDecoration(
                        isDense: true,
                        hintText: _index == 0
                            ? 'UID'
                            : switch (l.localeName) {
                                'zh' => '筛选已加载的用户',
                                'zh_Hant' => '篩選已載入的使用者',
                                _ => 'Filter loaded users',
                              },
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.close_rounded),
                          tooltip: l.commonClear,
                          onPressed: () {
                            _text.clear();
                            setState(() => _query = '');
                          },
                        ),
                      ),
                      radius: 24,
                    ),
                  ),
          ),
          leading: _search
              ? IconButton(
                  onPressed: _close,
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                  tooltip: l.commonCancel,
                )
              : null,
          actions: [
            if (!_search)
              IconButton(
                onPressed: () => setState(() => _search = true),
                icon: const Icon(Icons.search_rounded),
                tooltip: l.commonSearch,
              ),
            if (!_search && _index == 0)
              glassPopupButton<VoidCallback>(
                icon: const Icon(Icons.more_horiz_rounded),
                onSelected: (fn) => fn(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: widget.add,
                    child: Text(l.blacklistAddMid),
                  ),
                  PopupMenuItem(
                    value: widget.transfer,
                    child: Text(l.blacklistImportExport),
                  ),
                ],
              ),
            const SizedBox(width: 6),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(48),
            child: Obx(() {
              final total = c.total.value;
              return MobileRelationTabs(
                controller: widget.tabs,
                firstLabel: l.blacklistLocal,
                secondLabel: l.blacklistOnline,
                following: c.blackMids.length,
                followers: total < 0 ? null : total,
              );
            }),
          ),
        ),
        body: SafeArea(
          top: false,
          child: TabBarView(
            controller: widget.tabs,
            children: [_local(), _online()],
          ),
        ),
      ),
    );
  }

  Widget _removeButton(VoidCallback onTap) => TextButton(
    style: TextButton.styleFrom(
      backgroundColor: ColorScheme.of(context).onSurface.withValues(alpha: .06),
      foregroundColor: ColorScheme.of(context).onSurface,
      shape: const StadiumBorder(),
      side: BorderSide(
        color: ColorScheme.of(context).onSurface.withValues(alpha: .13),
        width: .7,
      ),
      minimumSize: const Size(72, 34),
      tapTargetSize: MaterialTapTargetSize.padded,
    ),
    onPressed: onTap,
    child: Text(
      context.l10n.commonRemove,
      style: const TextStyle(fontSize: 13),
    ),
  );

  Widget _local() {
    final query = _index == 0 ? _query : '';
    final users = c.blackMids
        .where((id) => id.toString().contains(query))
        .toList();
    return CustomScrollView(
      key: PageStorageKey('local-${query.isNotEmpty}'),
      slivers: [
        if (users.isEmpty)
          HttpError(scene: query.isEmpty ? null : GlassScene.search)
        else
          SliverList.builder(
            itemCount: users.length,
            itemBuilder: (_, i) {
              final id = users[i];
              void remove() => showConfirmDialog(
                context: context,
                title: Text(context.l10n.blacklistRemoveConfirm('$id')),
                onConfirm: () {
                  if (mounted) setState(() => c.blackMids.remove(id));
                },
              );
              return ListTile(
                key: ValueKey(id),
                leading: const Icon(Icons.person_outline_rounded),
                title: Text(
                  'UID $id',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => Get.toNamed('/member?mid=$id'),
                onLongPress: remove,
                trailing: _removeButton(remove),
              );
            },
          ),
      ],
    );
  }

  Widget _online() {
    final query = _index == 1 ? _query : '';
    return refreshIndicator(
      onRefresh: c.onRefresh,
      child: CustomScrollView(
        key: PageStorageKey('online-${query.isNotEmpty}'),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          Obx(() {
            final state = c.loadingState.value;
            if (state is Loading) {
              return SliverList.builder(
                itemCount: 10,
                itemBuilder: (_, _) => const MsgFeedTopSkeleton(),
              );
            }
            if (state case Error(:final errMsg)) {
              return HttpError(errMsg: errMsg, onReload: c.onReload);
            }
            final users = state.dataOrNull;
            final visible = users
                ?.where(
                  (u) =>
                      u.mid != null &&
                      (query.isEmpty ||
                          u.mid.toString().contains(query) ||
                          u.uname?.toLowerCase().contains(query) == true),
                )
                .toList();
            if (visible == null || visible.isEmpty) {
              return HttpError(
                scene: query.isEmpty ? null : GlassScene.search,
                onReload: query.isEmpty ? c.onReload : null,
              );
            }
            return SliverList.builder(
              itemCount: visible.length,
              itemBuilder: (_, i) {
                if (query.isEmpty &&
                    i == visible.length - 1 &&
                    !c.isEnd &&
                    !c.isLoading) {
                  c.onLoadMore();
                }
                final user = visible[i];
                final mid = user.mid!;
                final name = user.uname?.isNotEmpty == true
                    ? user.uname!
                    : 'UID $mid';
                return MobileRelationItem(
                  key: ValueKey(mid),
                  isOwner: false,
                  item: FollowItemModel(
                    mid: mid,
                    face: user.face,
                    uname: name,
                    sign: user.mtime == null
                        ? null
                        : context.l10n.blacklistAddedAt(
                            DateFormatUtils.format(
                              user.mtime,
                              format: DateFormatUtils.longFormatDs,
                            ),
                          ),
                  ),
                  trailing: _removeButton(() async {
                    if (await c.onRemove(context, i, name, mid) && mounted) {
                      setState(() {});
                    }
                  }),
                );
              },
            );
          }),
        ],
      ),
    );
  }
}
