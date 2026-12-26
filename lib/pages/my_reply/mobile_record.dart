import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/pages/video/reply/widgets/reply_item_grpc.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/id_utils.dart';
import 'package:ex_piliplus/utils/reply_visibility.dart';
import 'package:material_ui/material_ui.dart';

enum RecordSource {
  video(Icons.play_circle_outline),
  feed(Icons.dynamic_feed_rounded),
  article(Icons.article_outlined),
  other(Icons.chat_bubble_outline_rounded);

  const RecordSource(this.icon);
  final IconData icon;

  static RecordSource of(ReplyInfo reply) => switch (reply.type.toInt()) {
    1 => video,
    11 || 17 => feed,
    12 => article,
    _ => other,
  };

  String label(AppLocalizations l) => switch (this) {
    video => l.commonVideo,
    feed => l.navigationFeed,
    article => l.commonArticle,
    other => l.commonOther,
  };

  // The saved reply contains the source ID, but no source title or artwork.
  String reference(ReplyInfo r) => switch (this) {
    video when r.oid.toInt() > 0 => IdUtils.av2bv(r.oid.toInt()),
    article => 'cv${r.oid}',
    _ => r.oid.toString(),
  };
}

DateTime? _date(ReplyInfo reply) {
  final seconds = reply.ctime.toInt();
  if (seconds <= 0 || seconds > 8640000000000) return null;
  return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
}

Map<DateTime?, List<ReplyInfo>> replyRecordDays(
  Iterable<ReplyInfo> records, {
  RecordSource? source,
  String query = '',
}) {
  final groups = <DateTime?, List<ReplyInfo>>{};
  final term = query.trim().toLowerCase();
  for (final reply in records) {
    final kind = RecordSource.of(reply);
    if (source != null && source != kind) continue;
    if (term.isNotEmpty &&
        !reply.content.message.toLowerCase().contains(term) &&
        !reply.oid.toString().contains(term) &&
        !kind.reference(reply).toLowerCase().contains(term)) {
      continue;
    }
    final date = _date(reply);
    final day = date == null ? null : DateUtils.dateOnly(date);
    (groups[day] ??= []).add(reply);
  }
  return groups;
}

class MobileReplyRecords extends StatefulWidget {
  const MobileReplyRecords({
    super.key,
    required this.records,
    required this.onOpen,
    required this.onSource,
    required this.onCheck,
    required this.onDelete,
    required this.onRefresh,
    required this.onImport,
    required this.onExport,
    this.onClear,
  });

  final List<ReplyInfo> records;
  final ValueChanged<ReplyInfo> onOpen, onSource, onCheck, onDelete;
  final VoidCallback onRefresh, onImport, onExport;
  final VoidCallback? onClear;
  @override
  State<MobileReplyRecords> createState() => _MobileReplyRecordsState();
}

class _MobileReplyRecordsState extends State<MobileReplyRecords> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  bool _editing = false;
  RecordSource? _source;

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _filter(VoidCallback update) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(update);
  }

  void _cancel() => _filter(() {
    _editing = false;
    _search.clear();
  });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final filters = widget.records.map(RecordSource.of).toSet();
    if (!filters.contains(_source)) _source = null;
    final days = replyRecordDays(
      widget.records,
      source: _source,
      query: _search.text,
    );
    final colors = ColorScheme.of(context);
    final loc = MaterialLocalizations.of(context);
    final today = DateUtils.dateOnly(DateTime.now());
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    String heading(DateTime? day) {
      if (day == null) return l.commonOther;
      if (day == today) return l.homeToday;
      if (day == yesterday) {
        return l.localeName.startsWith('zh') ? '昨天' : 'Yesterday';
      }
      return loc.formatMediumDate(day);
    }

    return PopScope(
      canPop: !_editing,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _editing) _cancel();
      },
      child: Scaffold(
        appBar: LibraryAppBar(
          title: _editing
              ? TextField(
                  controller: _search,
                  autofocus: true,
                  textInputAction: .search,
                  onChanged: (_) => _filter(() {}),
                  decoration: glassInput(
                    context,
                    InputDecoration(
                      hintText: l.commonSearch,
                      isDense: true,
                      suffixIcon: IconButton(
                        tooltip: l.commonClear,
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => _filter(_search.clear),
                      ),
                    ),
                    radius: 24,
                  ),
                )
              : Text(l.myCommentsTitle),
          leading: !_editing
              ? null
              : IconButton(
                  tooltip: l.commonCancel,
                  onPressed: _cancel,
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                ),
          actions: [
            if (!_editing) ...[
              IconButton(
                tooltip: l.commonSearch,
                icon: const Icon(Icons.search_rounded),
                onPressed: () => setState(() => _editing = true),
              ),
              glassPopupButton<VoidCallback>(
                tooltip: loc.moreButtonTooltip,
                icon: const Icon(Icons.more_horiz_rounded),
                onSelected: (action) => action(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: widget.onImport,
                    child: Text(l.commonImport),
                  ),
                  PopupMenuItem(
                    value: widget.onExport,
                    child: Text(l.commonExport),
                  ),
                  PopupMenuItem(
                    value: widget.onRefresh,
                    child: Text(l.commonRefresh),
                  ),
                  if (widget.onClear case final clear?)
                    PopupMenuItem(
                      value: clear,
                      child: Text(
                        l.commonClear,
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                ],
              ),
            ],
          ],
          bottom: filters.length < 2
              ? null
              : PreferredSize(
                  preferredSize: const Size.fromHeight(48),
                  child: SizedBox(
                    height: 48,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      children: [
                        for (final source in <RecordSource?>[
                          null,
                          ...RecordSource.values.where(filters.contains),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(source?.label(l) ?? l.historyAll),
                              showCheckmark: false,
                              selected: _source == source,
                              onSelected: (_) =>
                                  _filter(() => _source = source),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
        ),
        body: SafeArea(
          top: false,
          child: CustomScrollView(
            controller: _scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              if (days.isEmpty)
                HttpError(
                  scene: _search.text.trim().isEmpty
                      ? GlassScene.comment
                      : GlassScene.search,
                ),
              for (final group in days.entries)
                SliverMainAxisGroup(
                  slivers: [
                    PinnedHeaderSliver(
                      child: ColoredBox(
                        color: Theme.of(context).scaffoldBackgroundColor,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                          child: Semantics(
                            header: true,
                            child: Text(
                              heading(group.key),
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SliverList.builder(
                      itemCount: group.value.length,
                      itemBuilder: (context, index) {
                        final reply = group.value[index];
                        final source = RecordSource.of(reply);
                        return ReplyItemGrpc(
                          key: ValueKey(reply.id),
                          replyItem: reply,
                          replyLevel: 0,
                          onCheckReply: widget.onCheck,
                          onDelete: (item, _) => widget.onDelete(item),
                          historyBuilder: (body, more) => InkWell(
                            onTap: () => widget.onOpen(reply),
                            onLongPress: more,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      if (_date(reply) case final time?)
                                        Flexible(
                                          child: Text(
                                            loc.formatTimeOfDay(
                                              TimeOfDay.fromDateTime(time),
                                              alwaysUse24HourFormat: true,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelLarge
                                                ?.copyWith(
                                                  color:
                                                      colors.onSurfaceVariant,
                                                ),
                                          ),
                                        ),
                                      const Spacer(),
                                      Flexible(
                                        flex: 2,
                                        child: _VisibilityBadge(reply: reply),
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.more_horiz_rounded,
                                        ),
                                        onPressed: more,
                                        tooltip: loc.moreButtonTooltip,
                                      ),
                                    ],
                                  ),
                                  body,
                                  const SizedBox(height: 10),
                                  Material(
                                    color: colors.surfaceContainerHighest
                                        .withValues(alpha: .46),
                                    borderRadius: BorderRadius.circular(14),
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                      onTap: () => widget.onSource(reply),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 11,
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              source.icon,
                                              color: colors.primary,
                                              size: 20,
                                            ),
                                            const SizedBox(width: 9),
                                            Expanded(
                                              child: Text(
                                                '${source.label(l)}  ${source.reference(reply)}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodyMedium,
                                              ),
                                            ),
                                            Icon(
                                              Icons.chevron_right_rounded,
                                              size: 18,
                                              color: colors.outline,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Divider(
                                    height: 1,
                                    thickness: .5,
                                    color: colors.outlineVariant.withValues(
                                      alpha: .55,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VisibilityBadge extends StatelessWidget {
  const _VisibilityBadge({required this.reply});
  final ReplyInfo reply;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      Accounts.mainRevision,
      ReplyVisibilityStore.revision,
    ]),
    builder: (context, _) {
      final status = ReplyVisibilityStore.read(reply, Accounts.main.mid);
      if (status == null) return const SizedBox.shrink();
      final colors = ColorScheme.of(context);
      final (label, icon, color) = switch (status) {
        .visible => (
          context.l10n.replyStatusVisible,
          Icons.check_circle_outline_rounded,
          colors.primary,
        ),
        .restricted => (
          context.l10n.replyStatusRestricted,
          Icons.visibility_off_outlined,
          colors.error,
        ),
        .missing => (
          context.l10n.replyStatusMissing,
          Icons.help_outline_rounded,
          colors.onSurfaceVariant,
        ),
      };
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 15),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color, fontSize: 12),
            ),
          ),
        ],
      );
    },
  );
}
