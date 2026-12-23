import 'package:ex_piliplus/router/mobile_page_route.dart';
import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/dynamics/up.dart';
import 'package:ex_piliplus/models/member/tags.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/author_wheel.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/author_wheel_motion.dart';
import 'package:ex_piliplus/pages/follow/child/child_controller.dart';
import 'package:ex_piliplus/pages/follow/child/child_view.dart';
import 'package:ex_piliplus/pages/follow/controller.dart';
import 'package:ex_piliplus/pages/follow_tag_sort/view.dart';
import 'package:ex_piliplus/utils/bili_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/request_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MobileFollowContent extends StatefulWidget {
  const MobileFollowContent({
    super.key,
    required this.controller,
    required this.active,
    required this.query,
  });
  final FollowController controller;
  final bool active;
  final String query;

  @override
  State<MobileFollowContent> createState() => _MobileFollowContentState();
}

class _MobileFollowContentState extends State<MobileFollowContent>
    with AutomaticKeepAliveClientMixin {
  FollowController get owner => widget.controller;
  late final _wheelChanges = GStorage.setting.watch(
    key: SettingBoxKey.followWheelAuthors,
  );

  // Reuse the unfiltered list (including its page cursor) even when the
  // dropdown starts on a custom group. No second request for existing rows.
  FollowChildController _allFollowing() {
    final tag = '${owner.tag}null';
    if (Get.isRegistered<FollowChildController>(tag: tag)) {
      return Get.find<FollowChildController>(tag: tag);
    }
    return Get.put(
      FollowChildController(owner, owner.mid, null, useParentSort: true),
      tag: tag,
    );
  }

  int? _selected;
  bool _hasSelection = false;

  @override
  bool get wantKeepAlive => true;

  void _select(int? id) {
    if (!mounted || owner.isClosed) return;
    final index = owner.tabs.indexWhere((e) => e.tagid == id);
    if (index < 0) return;
    owner.tabController?.index = index;
    setState(() {
      _selected = id;
      _hasSelection = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (!owner.isOwner) return _list(null);
    return StreamBuilder(
      stream: _wheelChanges,
      builder: (_, _) => Obx(() {
        final state = owner.followState.value;
        if (state is Loading) return m3eLoading;
        final tags = owner.tabs.toList();
        final groups = state.isSuccess && tags.isNotEmpty;
        final selected = groups
            ? _hasSelection
                  ? tags.indexWhere((item) => item.tagid == _selected)
                  : owner.tabController?.index ?? 0
            : 0;
        final index = selected < 0 || selected >= tags.length ? 0 : selected;
        final group = groups ? tags[index] : null;
        final authors = widget.active && Pref.followWheelAuthors
            ? _allFollowing()
            : null;
        return FollowGroupWheel(
          enabled: widget.active,
          authors: authors == null
              ? null
              : () => [
                  for (final user
                      in authors.loadingState.value.dataOrNull ?? const [])
                    if (user.mid > 0 &&
                        user.attribute != -1 &&
                        user.attribute != 128)
                      user,
                ],
          loadMore: authors?.onLoadMore,
          onAuthor: (mid) => Get.toNamed('/member?mid=$mid'),
          tags: tags,
          selected: index,
          onSelect: _select,
          child: Column(
            children: [
              _toolbar(group, groups),
              Expanded(child: _list(group?.tagid)),
            ],
          ),
        );
      }),
    );
  }

  Widget _list(int? id) => FollowChildPage(
    key: ValueKey(id),
    tag: owner.tag,
    controller: owner,
    mid: owner.mid,
    tagid: id,
    useParentSort: owner.isOwner,
    mobileRelations: true,
    query: widget.query,
  );

  String _name(MemberTagItemModel? tag) =>
      tag?.tagid == null ? context.l10n.followAll : tag!.name ?? '';

  Widget _toolbar(MemberTagItemModel? group, bool groups) {
    final l10n = context.l10n;
    final colors = ColorScheme.of(context);
    final order = owner.orderType.value;
    PopupMenuItem<VoidCallback> action(
      String text,
      IconData icon,
      VoidCallback callback,
    ) => PopupMenuItem(
      value: callback,
      child: Row(
        spacing: 12,
        children: [
          Icon(icon, size: 19),
          Expanded(child: Text(text)),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: glassPopupButton<VoidCallback>(
              position: PopupMenuPosition.under,
              tooltip: l10n.followAll,
              onSelected: (callback) => callback(),
              itemBuilder: (_) => [
                if (groups) ...[
                  for (final tag in owner.tabs)
                    PopupMenuItem(
                      value: () => _select(tag.tagid),
                      child: Row(
                        spacing: 10,
                        children: [
                          SizedBox.square(
                            dimension: 19,
                            child: tag.tagid == group?.tagid
                                ? Icon(
                                    Icons.check,
                                    size: 19,
                                    color: colors.primary,
                                  )
                                : null,
                          ),
                          Expanded(
                            child: Text(
                              _name(tag),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (tag.count != null) Text('${tag.count}'),
                        ],
                      ),
                    ),
                  const PopupMenuDivider(),
                ] else
                  action(
                    l10n.commonTapToRetry,
                    Icons.refresh,
                    owner.queryFollowUpTags,
                  ),
                action(
                  l10n.followNewGroup,
                  Icons.add,
                  () =>
                      RequestUtils.createFavTag(context, owner.onCreateFavTag),
                ),
                if (groups)
                  action(
                    l10n.followSortGroups,
                    Icons.sort,
                    () => MobilePageRoute.open(
                      FollowTagSortPage(controller: owner),
                    ),
                  ),
                if (group != null &&
                    BiliUtils.isCustomFollowTag(group.tagid)) ...[
                  action(
                    l10n.followRenameGroup,
                    Icons.edit_outlined,
                    () => _rename(group),
                  ),
                  action(
                    l10n.followDeleteGroup,
                    Icons.delete_outline,
                    () => _delete(group),
                  ),
                ],
              ],
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    Flexible(
                      child: Text(
                        _name(group),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (group?.count != null)
                      Text(
                        '${group!.count}',
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Align(
              widthFactor: 1,
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () {
                  owner.toggleOrderType();
                  if (!groups) _allFollowing().onReload();
                },
                icon: const Icon(Icons.swap_vert_rounded, size: 18),
                label: Text(
                  order.localizedTitle(l10n),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _rename(MemberTagItemModel group) async {
    var value = group.name ?? '';
    final confirmed = await showConfirmDialog(
      context: context,
      title: Text(context.l10n.followEditGroupName),
      content: TextFormField(
        initialValue: value,
        autofocus: true,
        inputFormatters: [LengthLimitingTextInputFormatter(16)],
        onChanged: (text) => value = text.trim(),
      ),
    );
    if (mounted && confirmed && value.isNotEmpty && value != group.name) {
      await owner.onUpdateTag(group, value);
    }
  }

  Future<void> _delete(MemberTagItemModel group) async {
    final confirmed = await showConfirmDialog(
      context: context,
      actionType: ConfirmAction.delete,
      title: Text(context.l10n.followDeleteGroup),
      content: Text(context.l10n.followDeleteGroupDescription),
    );
    if (!mounted || !confirmed) return;
    final index = owner.tabs.indexOf(group);
    if (index < 1) return;
    await owner.onDelTag(index, group.tagid!);
    if (mounted && !owner.tabs.contains(group)) _select(null);
  }
}

/// The portal participates in the hit test before the route's back recognizer.
/// Only horizontal drags starting in the existing lower edge zones compete.
class FollowGroupWheel extends StatefulWidget {
  const FollowGroupWheel({
    super.key,
    required this.enabled,
    required this.tags,
    required this.selected,
    required this.onSelect,
    required this.child,
    this.pulse,
    this.authors,
    this.loadMore,
    this.onAuthor,
  });

  final bool enabled;
  final List<MemberTagItemModel> tags;
  final int selected;
  final ValueChanged<int?> onSelect;
  final Widget child;
  final ValueChanged<WheelPulse>? pulse;
  final List<UpItem> Function()? authors;
  final Future<void> Function()? loadMore;
  final ValueChanged<int>? onAuthor;

  @override
  State<FollowGroupWheel> createState() => _FollowGroupWheelState();
}

class _FollowGroupWheelState extends State<FollowGroupWheel> {
  int? _lastAuthor;
  final _portal = OverlayPortalController()..show();

  @override
  Widget build(BuildContext context) => OverlayPortal(
    controller: _portal,
    overlayChildBuilder: (context) {
      if (!widget.enabled || ModalRoute.isCurrentOf(context) == false) {
        return const SizedBox.shrink();
      }
      final authors = widget.authors;
      if (authors != null) {
        return Positioned.fill(
          child: Obx(() {
            if (authors().isEmpty) return const SizedBox.shrink();
            return AuthorWheel(
              key: const ValueKey('follow-authors'),
              pulse: widget.pulse,
              loadMore: widget.loadMore,
              data: (_) => (
                authors: authors(),
                selected: _lastAuthor ?? -1,
                live: const <int>{},
              ),
              select: (item, _) {
                _lastAuthor = item.mid;
                widget.onAuthor?.call(item.mid);
              },
              child: const SizedBox.shrink(),
            );
          }),
        );
      }
      if (widget.tags.length <= 1) return const SizedBox.shrink();
      // API tag IDs include zero and negatives. Use a local index only for the wheel.
      return Positioned.fill(
        child: AuthorWheel(
          pulse: widget.pulse,
          data: (context) => (
            authors: [
              for (final (index, group) in widget.tags.indexed)
                _GroupSlot(
                  mid: index,
                  tagId: group.tagid,
                  uname: group.tagid == null
                      ? context.l10n.followAll
                      : group.name,
                ),
            ],
            live: const <int>{},
            selected: widget.selected,
          ),
          select: (item, _) => widget.onSelect((item as _GroupSlot).tagId),
          itemBuilder: (item, accent) => Center(
            child: (item as _GroupSlot).tagId == null
                ? Icon(Icons.people_alt_outlined, color: accent, size: 29)
                : Text(
                    item.uname?.characters.take(1).toString() ?? '',
                    style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w600,
                      color: accent,
                    ),
                    textScaler: TextScaler.noScaling,
                  ),
          ),
          child: const SizedBox.shrink(),
        ),
      );
    },
    child: widget.child,
  );
}

class _GroupSlot extends UpItem {
  _GroupSlot({required super.mid, required super.uname, required this.tagId});
  final int? tagId;
}
