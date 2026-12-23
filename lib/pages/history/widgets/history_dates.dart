import 'package:ex_piliplus/models_new/history/list.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';

/// Local calendar days, including across daylight-saving changes.
DateTime _day(DateTime value) =>
    DateTime.utc(value.year, value.month, value.day);

typedef HistoryGroup = ({DateTime? day, int start, int count});

/// Adjacent items share a heading. Indexes still refer to the controller's
/// original ordering so paginating or selecting entries does not copy records.
List<HistoryGroup> historyGroups(
  List<HistoryItemModel> entries,
  DateTime now,
) {
  final today = _day(now);
  final groups = <HistoryGroup>[];
  DateTime? previous;
  var start = 0;
  for (var i = 0; i < entries.length; i++) {
    final at = entries[i].viewAt;
    final day = at == null || at <= 0
        ? null
        : _day(DateTime.fromMillisecondsSinceEpoch(at * 1000));
    final days = day == null ? null : today.difference(day).inDays;
    final key = days != null && days >= 2 && days < 7
        ? today.subtract(const Duration(days: 2))
        : day;
    if (previous != key && i > 0) {
      groups.add((day: previous, start: start, count: i - start));
      start = i;
    }
    previous = key;
  }
  if (start < entries.length) {
    groups.add((day: previous, start: start, count: entries.length - start));
  }
  return groups;
}

class HistoryDateHeader extends StatelessWidget {
  const HistoryDateHeader({super.key, required this.group, required this.now});

  final HistoryGroup group;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final day = group.day;
    final label = switch (day == null
        ? null
        : _day(now).difference(day).inDays) {
      0 => context.l10n.homeToday,
      1 =>
        Localizations.localeOf(context).languageCode == 'zh'
            ? '昨天'
            : 'Yesterday',
      2 => context.l10n.searchLastWeek,
      _ =>
        day == null
            ? context.l10n.historyTitle
            : MaterialLocalizations.of(context).formatMediumDate(day),
    };
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: ColoredBox(
        color: theme.scaffoldBackgroundColor,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '${group.count}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
