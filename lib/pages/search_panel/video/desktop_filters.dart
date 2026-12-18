import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/search/video_search_type.dart';

enum DesktopSearchPublicationTime {
  all,
  day,
  week,
  month,
  halfYear,
  custom;

  String label(AppLocalizations l10n) {
    final chinese = l10n.localeName.startsWith('zh');
    final traditional =
        l10n.localeName.contains('Hant') ||
        l10n.localeName.endsWith('TW') ||
        l10n.localeName.endsWith('HK');
    return switch (this) {
      .all => l10n.searchAnyTime,
      .day => l10n.searchLastDay,
      .week => l10n.searchLastWeek,
      .month => chinese ? '最近一月' : 'Past month',
      .halfYear => l10n.searchLastSixMonths,
      .custom =>
        chinese
            ? traditional
                  ? '自訂日期'
                  : '自定义日期'
            : 'Custom dates',
    };
  }
}

class DesktopSearchFilters {
  const DesktopSearchFilters({
    this.time = .all,
    this.range,
    this.duration = .all,
    this.zone = .all,
  });

  final DesktopSearchPublicationTime time;
  final ({DateTime start, DateTime end})? range;
  final VideoDurationType duration;
  final VideoZoneType zone;

  bool get hasTime => time != .all;

  DesktopSearchFilters copyWith({
    DesktopSearchPublicationTime? time,
    ({DateTime start, DateTime end})? range,
    VideoDurationType? duration,
    VideoZoneType? zone,
  }) => DesktopSearchFilters(
    time: time ?? this.time,
    range: (time ?? this.time) == .custom ? range ?? this.range : null,
    duration: duration ?? this.duration,
    zone: zone ?? this.zone,
  );

  (int?, int?) queryRange(DateTime now) {
    if (time == .all) return (null, null);
    if (time == .custom && range == null) return (null, null);
    final daysBack = switch (time) {
      .week => 6,
      .month => 29,
      .halfYear => 179,
      _ => 0,
    };
    final from =
        range?.start ?? DateTime(now.year, now.month, now.day - daysBack);
    final to = range?.end ?? now;
    return (
      DateTime(from.year, from.month, from.day).millisecondsSinceEpoch ~/ 1000,
      DateTime(to.year, to.month, to.day, 23, 59, 59).millisecondsSinceEpoch ~/
          1000,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DesktopSearchFilters &&
      time == other.time &&
      range == other.range &&
      duration == other.duration &&
      zone == other.zone;

  @override
  int get hashCode => Object.hash(time, range, duration, zone);
}
