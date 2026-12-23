import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

class NoticeScaffold extends StatelessWidget {
  const NoticeScaffold({
    super.key,
    required this.title,
    required this.onRefresh,
    required this.sliver,
    this.settings,
  });

  final String title;
  final Future<void> Function() onRefresh;
  final Widget sliver;
  final VoidCallback? settings;

  @override
  Widget build(BuildContext context) {
    final panel = DesktopSidePanelScope.maybeOf(context);
    final mobile = PlatformUtils.isMobile;
    final actions = [
      if (settings != null) ...[
        IconButton(
          tooltip: context.l10n.commonSettings,
          onPressed: settings,
          icon: Icon(
            mobile ? Icons.tune_rounded : Icons.settings,
            size: 20,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: 10),
      ],
    ];
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: mobile
          ? LibraryAppBar(title: Text(title), actions: actions)
          : AppBar(
              leading: panel?.leading(context),
              title: Text(title),
              actions: actions,
            ),
      body: refreshIndicator(
        onRefresh: onRefresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: EdgeInsets.only(
                bottom:
                    MediaQuery.viewPaddingOf(context).bottom +
                    (mobile || panel != null ? 12 : 100),
              ),
              sliver: sliver,
            ),
          ],
        ),
      ),
    );
  }
}

DateTime? noticeDate(int? seconds) => seconds == null || seconds <= 0
    ? null
    : DateTime.fromMillisecondsSinceEpoch(seconds * 1000);

DateTime? systemNoticeDate(String? value) =>
    value == null ? null : DateTime.tryParse(value)?.toLocal();

String noticeDay(BuildContext context, DateTime date, DateTime now) {
  if (DateUtils.isSameDay(date, now)) return context.l10n.homeToday;
  if (DateUtils.isSameDay(date, DateTime(now.year, now.month, now.day - 1))) {
    return Localizations.localeOf(context).languageCode == 'en'
        ? 'Yesterday'
        : context.l10n.timeYesterdayAt('').trim();
  }
  final local = MaterialLocalizations.of(context);
  return date.year == now.year
      ? local.formatShortMonthDay(date)
      : local.formatShortDate(date);
}

enum _NoticeAction { copy, delete, mute }

/// Adjacent dates are read from the actual paged list. No flattened copy or
/// second set of indices is needed when removing an item or appending a page.
class MobileNotice extends StatelessWidget {
  const MobileNotice({
    super.key,
    required this.name,
    required this.date,
    this.previous,
    this.avatar,
    this.action,
    this.content,
    this.quote,
    this.image,
    this.onTap,
    this.onDelete,
    this.onToggleMute,
    this.muted = false,
    this.systemBody,
    this.originalTime,
  });

  final String name;
  final String? action, content, quote, image, originalTime;
  final DateTime? date, previous;
  final VoidCallback? onTap, onDelete, onToggleMute;
  final bool muted;
  final Widget? avatar, systemBody;

  Future<void> _menu(BuildContext context, Offset position) async {
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final point = overlay.globalToLocal(position);
    final l10n = context.l10n;
    final copy = content?.trim();
    PopupMenuItem<_NoticeAction> entry(
      _NoticeAction value,
      IconData icon,
      String label,
    ) {
      final color = value == _NoticeAction.delete
          ? Theme.of(context).colorScheme.error
          : null;
      return PopupMenuItem(
        value: value,
        child: Row(
          spacing: 10,
          children: [
            Icon(icon, size: 19, color: color),
            Flexible(
              child: Text(label, style: TextStyle(color: color)),
            ),
          ],
        ),
      );
    }

    final selection = await showGlassMenu<_NoticeAction>(
      context: context,
      position: RelativeRect.fromSize(point & Size.zero, overlay.size),
      items: [
        if (copy != null && copy.isNotEmpty)
          entry(_NoticeAction.copy, Icons.copy_outlined, l10n.commonCopy),
        if (onToggleMute != null)
          entry(
            _NoticeAction.mute,
            muted
                ? Icons.notifications_outlined
                : Icons.notifications_off_outlined,
            muted
                ? l10n.messagesReceiveNotifications
                : l10n.messagesStopNotifications,
          ),
        if (onDelete != null)
          entry(
            _NoticeAction.delete,
            Icons.delete_outline_rounded,
            l10n.commonDelete,
          ),
      ],
    );
    if (!context.mounted) return;
    switch (selection) {
      case _NoticeAction.copy:
        await Utils.copyText(copy!);
      case _NoticeAction.delete:
        onDelete?.call();
      case _NoticeAction.mute:
        onToggleMute?.call();
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final system = systemBody != null;
    final showDay = date != null && !DateUtils.isSameDay(date, previous);
    final time = date == null
        ? originalTime ?? ''
        : MaterialLocalizations.of(context).formatTimeOfDay(
            TimeOfDay.fromDateTime(date!),
            alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
          );
    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            name,
            maxLines: system ? null : 2,
            overflow: system ? null : TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.35,
            ),
          ),
        ),
        if (muted) ...[
          const SizedBox(width: 5),
          Icon(
            Icons.notifications_off_outlined,
            size: 15,
            color: colors.onSurfaceVariant,
          ),
        ],
        if (time.isNotEmpty) ...[
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              time,
              textAlign: TextAlign.end,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ],
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        if (action?.trim().isNotEmpty == true)
          Text(
            action!.trim(),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.45,
            ),
          ),
        if (systemBody case final body?) ...[
          const SizedBox(height: 10),
          body,
        ] else if (content?.isNotEmpty == true) ...[
          const SizedBox(height: 6),
          Text(
            content!,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: 15,
              height: 1.5,
            ),
          ),
        ],
        if (quote?.isNotEmpty == true || image?.isNotEmpty == true) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.onSurface.withValues(alpha: .045),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                width: .5,
                color: colors.outlineVariant.withValues(alpha: .4),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 9,
              children: [
                if (image?.isNotEmpty == true)
                  NetworkImgLayer(
                    width: 44,
                    height: 44,
                    src: image,
                    borderRadius: const BorderRadius.all(Radius.circular(9)),
                  ),
                if (quote?.isNotEmpty == true)
                  Expanded(
                    child: Text(
                      quote!,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        height: 1.45,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
    return SafeArea(
      top: false,
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showDay)
            Semantics(
              header: true,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
                child: Text(
                  noticeDay(context, date!, DateTime.now()),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            )
          else if (!system)
            Divider(
              height: 1,
              thickness: .5,
              indent: 72,
              endIndent: 16,
              color: colors.outlineVariant.withValues(alpha: .45),
            ),
          Padding(
            padding: system
                ? const EdgeInsets.fromLTRB(14, 8, 14, 4)
                : EdgeInsets.zero,
            child: Material(
              color: system ? colors.surfaceContainer : Colors.transparent,
              shape: system
                  ? RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(
                        color: colors.outlineVariant.withValues(alpha: .35),
                        width: .5,
                      ),
                    )
                  : null,
              clipBehavior: system ? Clip.antiAlias : Clip.none,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onLongPressStart:
                    onDelete == null &&
                        onToggleMute == null &&
                        content?.trim().isNotEmpty != true
                    ? null
                    : (details) => _menu(context, details.globalPosition),
                child: InkWell(
                  onTap: onTap,
                  child: Padding(
                    padding: system
                        ? const EdgeInsets.all(16)
                        : const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                    child: avatar == null
                        ? body
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 11,
                            children: [
                              avatar!,
                              Expanded(child: body),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
