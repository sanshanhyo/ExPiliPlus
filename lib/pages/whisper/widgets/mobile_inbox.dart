import 'package:ex_piliplus/pages/common/common_whisper_controller.dart';
import 'package:ex_piliplus/common/skeleton/whisper_item.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/grpc/bilibili/app/im/v1.pb.dart'
    show Session, ThreeDotItem;
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/pages/whisper/controller.dart';
import 'package:ex_piliplus/pages/whisper/widgets/item.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/theme_ext.dart';
import 'package:ex_piliplus/utils/extension/three_dot_ext.dart';
import 'package:ex_piliplus/utils/theme_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class MobileInbox extends StatefulWidget {
  const MobileInbox({
    super.key,
    required WhisperController this.controller,
    required this.openFeed,
    required this.runAction,
  }) : folderName = null,
       folderMenu = null;

  const MobileInbox.folder({
    super.key,
    required this.controller,
    required String this.folderName,
    required Rx<List<ThreeDotItem>?> this.folderMenu,
    required this.runAction,
  }) : openFeed = null;

  final CommonWhisperController controller;
  final ValueChanged<String>? openFeed;
  final String? folderName;
  final Rx<List<ThreeDotItem>?>? folderMenu;
  final ValueChanged<ThreeDotItem> runAction;
  @override
  State<MobileInbox> createState() => _MobileInboxState();
}

List<int> matchingSessions(
  List<Session> sessions,
  String query,
  bool unreadOnly,
) {
  final term = query.trim().toLowerCase();
  return [
    for (final (i, item) in sessions.indexed)
      if ((!unreadOnly || sessionHasUnread(item)) &&
          (term.isEmpty ||
              item.sessionInfo.sessionName.toLowerCase().contains(term) ||
              item.msgSummary.rawMsg.toLowerCase().contains(term)))
        i,
  ];
}

class _MobileInboxState extends State<MobileInbox> {
  CommonWhisperController get inbox => widget.controller;
  final _search = TextEditingController();
  final _focus = FocusNode();
  bool _searching = false, _unreadOnly = false;
  String _term = '';
  bool _more = false;

  @override
  void dispose() {
    _focus.dispose();
    _search.dispose();
    super.dispose();
  }

  void _closeSearch() {
    _focus.unfocus();
    _search.clear();
    setState(() {
      _searching = false;
      _term = '';
    });
  }

  Widget _field(BuildContext context) => TextField(
    autofocus: true,
    focusNode: _focus,
    controller: _search,
    textInputAction: TextInputAction.search,
    onChanged: (q) => setState(() => _term = q.trim()),
    decoration: glassInput(
      context,
      InputDecoration(
        hintText: context.l10n.inboxSearch,
        isDense: true,
        contentPadding: const EdgeInsets.only(
          left: 14,
          right: 6,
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
            _search.clear();
            _focus.requestFocus();
            setState(() => _term = '');
          },
        ),
      ),
      radius: 24,
    ),
  );

  Widget _menu(BuildContext context) {
    if (widget.folderMenu case final menu?) {
      return Obx(() {
        final items = menu.value;
        if (items == null || items.isEmpty) return const SizedBox.shrink();
        return glassPopupButton<ThreeDotItem>(
          icon: const Icon(Icons.more_horiz_rounded),
          onSelected: widget.runAction,
          itemBuilder: (_) => [
            for (final item in items)
              PopupMenuItem(
                value: item,
                child: Row(
                  spacing: 10,
                  children: [
                    item.type.icon,
                    Flexible(
                      child: Text(item.type.localizedTitle(context, item)),
                    ),
                  ],
                ),
              ),
          ],
        );
      });
    }
    final inbox = widget.controller as WhisperController;
    final theme = Theme.of(context);
    return glassPopupButton<VoidCallback>(
      icon: const Icon(Icons.more_horiz_rounded),
      onSelected: (action) => action(),
      itemBuilder: (_) {
        final items = <ThreeDotItem>[...?inbox.threeDotItems.value];
        for (final item in inbox.outsideItem.value ?? const <ThreeDotItem>[]) {
          if (!items.any((i) => i.type == item.type && i.url == item.url)) {
            items.add(item);
          }
        }
        return [
          PopupMenuItem(
            value: () => Get.toNamed(
              '/webview',
              parameters: {
                'url':
                    'https://www.bilibili.com/h5/follow/newFans?navhide=1&${ThemeUtils.themeUrl(theme.isDark)}',
              },
            ),
            child: Row(
              spacing: 10,
              children: [
                const Icon(Icons.person_add_alt_rounded, size: 20),
                Flexible(child: Text(context.l10n.messagesNewFollowers)),
              ],
            ),
          ),
          for (final item in items)
            PopupMenuItem(
              value: () => widget.runAction(item),
              child: Row(
                spacing: 10,
                children: [
                  item.type.icon,
                  Flexible(
                    child: Text(item.type.localizedTitle(context, item)),
                  ),
                ],
              ),
            ),
        ];
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _searching) _closeSearch();
      },
      child: Scaffold(
        appBar: LibraryAppBar(
          title: AnimatedSwitcher(
            duration: VisualEffects.of(context).duration(150),
            child: _searching
                ? _field(context)
                : Text(
                    widget.folderName ?? l.messagesTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
          ),
          leading: _searching
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                  tooltip: l.commonCancel,
                  onPressed: _closeSearch,
                )
              : null,
          actions: [
            if (!_searching) ...[
              IconButton(
                icon: const Icon(Icons.search_rounded),
                tooltip: l.commonSearch,
                onPressed: () => setState(() => _searching = true),
              ),
              _menu(context),
            ],
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: refreshIndicator(
            onRefresh: inbox.onRefresh,
            child: CustomScrollView(
              key: PageStorageKey((
                'inbox',
                inbox.sessionPageType,
                _searching,
                _unreadOnly,
              )),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                if (!_searching && widget.folderName == null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 18, 8, 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final (index, item)
                              in (inbox as WhisperController)
                                  .msgFeedTopItems
                                  .indexed)
                            Expanded(
                              child: Obx(
                                () => InboxShortcut(
                                  index: index,
                                  title: item.name,
                                  count: (inbox as WhisperController)
                                      .unreadCounts[index],
                                  enabled: item.enabled,
                                  onTap: () {
                                    if (!item.enabled) {
                                      SmartDialog.showToast(l.commonDisabled);
                                      return;
                                    }
                                    (inbox as WhisperController)
                                            .unreadCounts[index] =
                                        0;
                                    widget.openFeed!(item.route);
                                  },
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 6, 12, 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            l.settingsUnreadPrivateMessages,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Semantics(
                          selected: _unreadOnly,
                          child: TextButton.icon(
                            onPressed: () =>
                                setState(() => _unreadOnly = !_unreadOnly),
                            style: TextButton.styleFrom(
                              foregroundColor: _unreadOnly
                                  ? colors.primary
                                  : colors.onSurfaceVariant,
                              backgroundColor: _unreadOnly
                                  ? colors.primary.withValues(alpha: .12)
                                  : null,
                              shape: const StadiumBorder(),
                            ),
                            icon: Icon(
                              _unreadOnly
                                  ? Icons.check_rounded
                                  : Icons.filter_list_rounded,
                              size: 18,
                            ),
                            label: Text(l.inboxUnread),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.viewPaddingOf(context).bottom + 16,
                  ),
                  sliver: Obx(() => _body(inbox.loadingState.value)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(LoadingState<List<Session>?> state) {
    if (state case Error(:final errMsg)) {
      return HttpError(errMsg: errMsg, onReload: inbox.onReload);
    }
    if (state is Loading) {
      return SliverList.builder(
        itemCount: 8,
        itemBuilder: (_, _) => const WhisperItemSkeleton(),
      );
    }
    final sessions = state.data ?? const <Session>[];
    if (sessions.isEmpty) return HttpError(onReload: inbox.onReload);
    final filtered = _unreadOnly || _term.isNotEmpty;
    final indices = filtered
        ? matchingSessions(sessions, _term, _unreadOnly)
        : null;
    final count = indices?.length ?? sessions.length;
    return SliverMainAxisGroup(
      slivers: [
        if (count == 0)
          SliverToBoxAdapter(
            child: _term.isNotEmpty
                ? const HttpError(
                    isSliver: false,
                    scene: GlassScene.search,
                    safeArea: false,
                  )
                : Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(child: Text(context.l10n.inboxNoUnread)),
                  ),
          ),
        SliverList.separated(
          itemCount: count,
          itemBuilder: (context, i) {
            if (!filtered && i == count - 1) inbox.onLoadMore();
            final index = indices?[i] ?? i;
            final item = sessions[index];
            return WhisperSessionItem(
              key: ObjectKey(item),
              item: item,
              onRead: inbox.loadingState.refresh,
              onSetTop: (isTop, id) => inbox.onSetTop(item, index, isTop, id),
              onSetMute: (muted, uid) => inbox.onSetMute(item, muted, uid),
              onRemove: (uid) => inbox.onRemove(index, uid),
            );
          },
          separatorBuilder: (context, _) => Divider(
            indent: 84,
            height: .5,
            thickness: .5,
            color: Theme.of(context).colorScheme.outlineVariant
                .withValues(alpha: .39),
          ),
        ),
        if (filtered && !inbox.isEnd)
          SliverToBoxAdapter(
            child: Center(
              child: TextButton(
                onPressed: _more
                    ? null
                    : () async {
                        setState(() => _more = true);
                        try {
                          await inbox.onLoadMore();
                        } finally {
                          if (mounted) setState(() => _more = false);
                        }
                      },
                child: Text(context.l10n.inboxMore),
              ),
            ),
          ),
      ],
    );
  }
}

/// Four small curved highlights share one paint layer, no backdrop filters.
class InboxShortcut extends StatelessWidget {
  const InboxShortcut({
    super.key,
    required this.index,
    required this.title,
    required this.count,
    required this.onTap,
    this.enabled = true,
  });
  final int index, count;
  final String title;
  final bool enabled;
  final VoidCallback onTap;
  static const _icons = [
    Icons.chat_bubble_rounded,
    Icons.alternate_email_rounded,
    Icons.favorite_rounded,
    Icons.notifications_rounded,
  ];
  static const _tones = [
    Color(0xff3487fa),
    Color(0xff9765ed),
    Color(0xfff34d82),
    Color(0xfff49036),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tone = enabled ? _tones[index] : scheme.outline;
    final dark = scheme.brightness == Brightness.dark;
    final tint = Color.alphaBlend(
      tone.withValues(alpha: dark ? .32 : .16),
      scheme.surface,
    );
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Badge(
              isLabelVisible: count > 0,
              alignment: Alignment.topRight,
              label: Text(count > 99 ? '99+' : '$count'),
              child: Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color.lerp(tint, Colors.white, dark ? .20 : .62)!,
                      tint,
                      tone.withValues(alpha: dark ? .56 : .31),
                    ],
                  ),
                  border: Border.all(
                    width: .8,
                    color: tone.withValues(alpha: .34),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: tone.withValues(alpha: .095),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned(
                      top: 2,
                      left: 10,
                      right: 10,
                      child: Container(
                        height: 10,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.white.withValues(alpha: dark ? .24 : .8),
                              Colors.white.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Icon(
                      _icons[index],
                      size: 25,
                      color: Color.lerp(
                        tone,
                        dark ? Colors.white : Colors.black,
                        dark ? .43 : .18,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: enabled ? scheme.onSurface : scheme.outline,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
