import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion_surface.dart';
import 'package:ex_piliplus/grpc/reply.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/reply/reply_sort_type.dart';
import 'package:ex_piliplus/pages/setting/models/comment_author_filter_settings.dart';
import 'package:ex_piliplus/pages/setting/models/model.dart';
import 'package:ex_piliplus/pages/setting/pages/ai_comment_filter.dart';
import 'package:ex_piliplus/pages/common/reply/desktop_reply_owner.dart';
import 'package:ex_piliplus/services/ai_comment_filter_settings.dart';
import 'package:ex_piliplus/services/followed_uploader_comment_settings.dart';
import 'package:ex_piliplus/services/ojinjinnet_nano.dart';
import 'package:ex_piliplus/services/ojinjinnet_nano_model.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

enum _Action { ai, level, keywords, uploader, settings }

class DesktopReplyToolbar extends StatelessWidget {
  const DesktopReplyToolbar({
    super.key,
    required this.controller,
    this.mobile = false,
  });
  final bool mobile;

  final DesktopReplyOwner controller;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final l10n = context.l10n;
    return Obx(() {
      final selected = controller.sortType.value;
      final onlyUploader = controller.desktopFilters.onlyUploader.value;
      final loading = controller.loadingState.value is Loading;
      final active =
          onlyUploader ||
          ReplyGrpc.replyMinLevel > 0 ||
          ReplyGrpc.enableFilter ||
          AiCommentFilterSettings.enabled;
      if (mobile) {
        final count = controller.count.value;
        return Padding(
          padding: const EdgeInsetsDirectional.only(start: 14, end: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  count < 0 ? l10n.feedComment : l10n.replyCount(count),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (selected == ReplySortType.select)
                Text(selected.localizedLabel(l10n))
              else
                MobileReplySort(
                  selected: selected,
                  onChanged: (sort) {
                    if (controller.isLoading ||
                        controller.sortType.value == sort) {
                      return;
                    }
                    controller.queryBySort();
                    _top();
                  },
                ),
              IconButton(
                key: const ValueKey('mobile-reply-filter'),
                tooltip: l10n.searchFilter,
                icon: Icon(
                  Icons.filter_list_rounded,
                  size: 21,
                  color: active ? colors.primary : colors.onSurfaceVariant,
                ),
                onPressed: () async {
                  final action = await showGlassSheet<_Action>(
                    context: context,
                    useSafeArea: true,
                    isScrollControlled: true,
                    builder: (sheet) => SafeArea(
                      top: false,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(6, 8, 6, 12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: Text(
                                l10n.searchFilter,
                                textAlign: TextAlign.center,
                                style: Theme.of(sheet).textTheme.titleMedium,
                              ),
                            ),
                            for (final entry in _items(sheet))
                              if (entry is PopupMenuItem<_Action>)
                                ListTile(
                                  enabled: entry.enabled,
                                  title: entry.child,
                                  onTap: () =>
                                      Navigator.pop(sheet, entry.value),
                                )
                              else
                                const Divider(height: 8),
                          ],
                        ),
                      ),
                    ),
                  );
                  if (context.mounted && action != null) {
                    await _select(context, action);
                  }
                },
              ),
            ],
          ),
        );
      }
      final failure = controller.networkFailure.value;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 2, 6, 2),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final sort
                            in selected == ReplySortType.select
                                ? const [ReplySortType.select]
                                : const [ReplySortType.hot, ReplySortType.time])
                          Semantics(
                            selected: sort == selected,
                            child: TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(44, 34),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                foregroundColor: selected == sort
                                    ? colors.primary
                                    : colors.onSurfaceVariant,
                              ),
                              onPressed: () {
                                if (controller.sortType.value == sort ||
                                    controller.isLoading) {
                                  return;
                                }
                                controller.queryBySort();
                                _top();
                              },
                              child: Text(
                                sort.localizedLabel(l10n),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: sort == selected
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                glassPopupButton<_Action>(
                  key: const ValueKey('desktop-reply-filter'),
                  tooltip: l10n.searchFilter,
                  position: PopupMenuPosition.under,
                  offset: const Offset(0, 3),
                  popUpAnimationStyle: desktopPopupAnimationStyle(context),
                  color: colors.surfaceContainerHigh,
                  constraints: const BoxConstraints.tightFor(width: 256),
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.filter_list_rounded,
                    size: 20,
                    color: active ? colors.primary : colors.onSurfaceVariant,
                  ),
                  style: IconButton.styleFrom(
                    minimumSize: const Size.square(34),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onSelected: (action) => _select(context, action),
                  itemBuilder: _items,
                ),
                IconButton(
                  tooltip: l10n.commonRefresh,
                  constraints: const BoxConstraints.tightFor(
                    width: 34,
                    height: 34,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: loading
                      ? null
                      : () {
                          _top();
                          controller.onRefresh();
                        },
                  icon: const Icon(Icons.refresh_rounded, size: 19),
                ),
              ],
            ),
          ),
          if (failure != null)
            TextButton.icon(
              onPressed: controller.retryComments,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: Text(
                '${failure.errMsg ?? l10n.commonResourceLoadFailed} · ${l10n.commonTapToRetry}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      );
    });
  }

  void _top() {
    final scroll = controller.scrollController;
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  List<PopupMenuEntry<_Action>> _items(BuildContext context) {
    final l10n = context.l10n;
    final colors = ColorScheme.of(context);
    final level = ReplyGrpc.replyMinLevel;
    final hidden = controller.desktopFilters.hiddenCount(
      controller.loadingState.value.dataOrNull ?? const [],
      controller.upMid,
      hiddenByFollowRule: FollowedUploaderCommentSettings.replyFilter.isHidden,
    );
    PopupMenuItem<_Action> item(
      _Action action,
      String label, {
      String? value,
      bool enabled = true,
      bool? checked,
    }) => PopupMenuItem<_Action>(
      key: ValueKey('desktop-reply-filter-${action.name}'),
      value: action,
      enabled: enabled,
      height: 40,
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
          const SizedBox(width: 6),
          if (checked != null)
            Icon(
              checked ? Icons.toggle_on : Icons.toggle_off_outlined,
              size: 26,
              color: checked && enabled ? colors.primary : colors.outline,
            )
          else ...[
            if (value != null)
              Text(
                value,
                style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
              ),
            const Icon(Icons.chevron_right, size: 17),
          ],
        ],
      ),
    );
    return [
      if (OjinjinNano.isSupported)
        item(
          _Action.ai,
          l10n.aiCommentFilterTitle,
          checked: AiCommentFilterSettings.enabled,
        ),
      item(
        _Action.level,
        l10n.desktopReplyLevel,
        value: level > 0 ? 'Lv.$level' : l10n.commonDisabled,
      ),
      item(
        _Action.keywords,
        l10n.desktopReplyKeywords,
        value: ReplyGrpc.enableFilter
            ? l10n.onboardingStatusOn
            : l10n.commonDisabled,
      ),
      item(
        _Action.uploader,
        l10n.desktopReplyOnlyUploader,
        enabled:
            (controller.upMid?.toInt() ?? 0) > 0 ||
            controller.desktopFilters.onlyUploader.value,
        checked: controller.desktopFilters.onlyUploader.value,
      ),
      const PopupMenuDivider(),
      PopupMenuItem<_Action>(
        enabled: false,
        height: 32,
        child: Text(
          l10n.desktopReplyFilteredCount(hidden),
          style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
        ),
      ),
      item(_Action.settings, l10n.desktopReplyMoreSettings),
    ];
  }

  Future<void> _select(BuildContext context, _Action action) async {
    if (controller.isClosed) return;
    switch (action) {
      case _Action.uploader:
        controller.desktopFilters.onlyUploader.toggle();
        _top();
        return;
      case _Action.level:
        final model = commentAuthorFilterSettings(context).firstWhere(
          (model) => model.desktopId == 'replyMinLevel',
        ) as NormalModel;
        model.onTap!(context, controller.refreshDesktopComments);
        return;
      case _Action.keywords:
        final pattern = await _keywords(context);
        if (pattern == null || pattern.pattern == Pref.banWordForReply) return;
        await GStorage.setting.put(
          SettingBoxKey.banWordForReply,
          pattern.pattern,
        );
        ReplyGrpc.replyRegExp = pattern;
        ReplyGrpc.enableFilter = pattern.pattern.isNotEmpty;
      case _Action.ai:
        final model = OjinjinNanoModel.instance;
        if (AiCommentFilterSettings.enabled) {
          await AiCommentFilterSettings.setEnabled(false);
        } else {
          await model.refresh();
          if (!context.mounted) return;
          if (model.isAvailable) {
            await AiCommentFilterSettings.setEnabled(true, model: model);
          } else {
            final revision = AiCommentFilterSettings.revision.value;
            await showGlassDialog<void>(
              context: context,
              builder: (context) => Dialog(
                clipBehavior: Clip.antiAlias,
                child: SizedBox(
                  width: 440,
                  height: 480,
                  child: AiCommentFilterPage(model: model),
                ),
              ),
            );
            if (revision == AiCommentFilterSettings.revision.value) return;
          }
        }
      case _Action.settings:
        final previous = _settings();
        await Get.toNamed<void>('/setting?category=comments');
        if (_settings() == previous) return;
    }
    if (context.mounted && !controller.isClosed) {
      await controller.refreshDesktopComments();
    }
  }

  static Object _settings() => (
    AiCommentFilterSettings.revision.value,
    FollowedUploaderCommentSettings.revision.value,
    Pref.replyMinLevel,
    Pref.replyUidLengthLimit,
    Pref.replyUsernameFilterList,
    Pref.banWordForReply,
    Pref.blockAtOnlyReply,
    Pref.blockReplyAtCount,
    Pref.antiGoodsReply,
    Pref.filterIntro,
    Pref.replyLengthLimit,
    Pref.foldDepth,
    Pref.showReplyThreadButton,
  );

  Future<RegExp?> _keywords(BuildContext context) {
    final l10n = context.l10n;
    var value = Pref.banWordForReply;
    String? error;
    return showGlassDialog<RegExp>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, rebuild) => AlertDialog(
          title: Text(l10n.settingsCommentKeywordFilter),
          scrollable: true,
          content: TextFormField(
            autofocus: true,
            initialValue: value,
            maxLines: 4,
            minLines: 1,
            decoration: InputDecoration(
              helperText: l10n.settingsKeywordSeparatorHelp,
              helperMaxLines: 3,
              errorText: error,
            ),
            onChanged: (text) {
              value = text;
              if (error != null) rebuild(() => error = null);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.commonCancel),
            ),
            TextButton(
              onPressed: () {
                try {
                  final pattern = RegExp(value, caseSensitive: false);
                  Navigator.pop(context, pattern);
                } on FormatException {
                  rebuild(() => error = l10n.desktopReplyBadPattern);
                }
              },
              child: Text(l10n.commonConfirm),
            ),
          ],
        ),
      ),
    );
  }
}

/// Only local, already requested top-level comments can be matched. Avoid
/// automatically crawling every page on a video the uploader has not replied to.
Widget buildDesktopUploaderFooter(DesktopReplyOwner controller) => Builder(
  builder: (context) {
    final fold = controller.foldCard;
    final matching = controller.desktopFilters.visible(
      controller.loadingState.value.dataOrNull,
      controller.upMid,
    );
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (matching == null || matching.isEmpty)
            Text(
              context.l10n.desktopReplyEmptyUploader,
              textAlign: TextAlign.center,
            ),
          if (fold != null)
            TextButton(
              onPressed: controller.loadFoldList,
              child: Text(fold.bottomText),
            )
          else if (!controller.isEnd)
            TextButton(
              onPressed: controller.loadNextCommentsPage,
              child: Text(context.l10n.aiCommentFilterLoadNext),
            ),
        ],
      ),
    );
  },
);

class MobileReplySort extends StatelessWidget {
  const MobileReplySort({
    super.key,
    required this.selected,
    required this.onChanged,
  });
  final ReplySortType selected;
  final ValueChanged<ReplySortType> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    return SizedBox(
      width: 126,
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            top: 5,
            bottom: 5,
            child: GlassSurface(
              level: GlassLevel.light,
              padding: const EdgeInsets.all(3),
              child: AnimatedAlign(
                duration: VisualEffects.of(context).duration(180),
                curve: Curves.easeOutCubic,
                alignment: selected == ReplySortType.hot
                    ? AlignmentDirectional.centerStart
                    : AlignmentDirectional.centerEnd,
                child: FractionallySizedBox(
                  widthFactor: .5,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      color: colors.primary.withValues(alpha: .18),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final sort in const [ReplySortType.hot, ReplySortType.time])
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: selected == sort,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(sort),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            sort == ReplySortType.hot &&
                                    Localizations.localeOf(context)
                                            .languageCode ==
                                        'zh'
                                ? '热门'
                                : sort.localizedLabel(context.l10n),
                            style: TextStyle(
                              fontSize: 13,
                              color: selected == sort
                                  ? colors.primary
                                  : colors.onSurfaceVariant,
                              fontWeight: selected == sort
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
