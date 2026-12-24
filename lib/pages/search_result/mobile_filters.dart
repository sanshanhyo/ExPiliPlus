import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/models/common/search/article_search_type.dart';
import 'package:ex_piliplus/models/common/search/user_search_type.dart';
import 'package:ex_piliplus/models/common/search/video_search_type.dart';
import 'package:ex_piliplus/pages/search_panel/article/controller.dart';
import 'package:ex_piliplus/pages/search_panel/controller.dart';
import 'package:ex_piliplus/pages/search_panel/user/controller.dart';
import 'package:ex_piliplus/pages/search_panel/video/controller.dart';
import 'package:ex_piliplus/pages/search_panel/video/desktop_filters.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';

/// Filters are a local draft until confirmation, including the date range.
/// Dismissing a sheet must not change sorting or issue a new query.
Future<void> showMobileResultFilters(
  BuildContext context,
  SearchPanelController controller,
) async {
  final apply = await showGlassSheet<VoidCallback>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (context) => MobileFilterSheet(controller: controller),
  );
  if (apply != null && context.mounted && !controller.isClosed) {
    apply();
    await controller.onReload();
  }
}

class MobileFilterSheet extends StatefulWidget {
  const MobileFilterSheet({super.key, required this.controller});
  final SearchPanelController controller;
  @override
  State<MobileFilterSheet> createState() => _MobileFilterSheetState();
}

class _MobileFilterSheetState extends State<MobileFilterSheet> {
  SearchPanelController get c => widget.controller;
  late DesktopSearchFilters video;
  late UserOrderType userOrder;
  late UserType userKind;
  late ArticleOrderType articleOrder;
  late ArticleZoneType articleZone;
  @override
  void initState() {
    super.initState();
    video = c is SearchVideoController
        ? (c as SearchVideoController).desktopFilters.value
        : const DesktopSearchFilters();
    userOrder = c.userOrderType?.value ?? .def;
    userKind = c.userType?.value ?? .all;
    articleOrder = c is SearchArticleController
        ? (c as SearchArticleController).articleOrderType.value
        : .totalrank;
    articleZone = c.articleZoneType?.value ?? .all;
  }

  void _apply() {
    final target = c;
    switch (target) {
      case SearchVideoController():
        target.desktopFilters.value = video;
        target
          ..videoDurationType = video.duration
          ..videoZoneType = video.zone;
        final (start, end) = video.queryRange(DateTime.now());
        target
          ..pubBegin = start
          ..pubEnd = end;
      case SearchUserController():
        target.userOrderType!.value = userOrder;
        target.userType!.value = userKind;
        target.order = userOrder.order;
      case SearchArticleController():
        target.articleOrderType.value = articleOrder;
        target.articleZoneType!.value = articleZone;
        target.order = articleOrder.order;
    }
  }

  void _reset() => setState(() {
    video = const DesktopSearchFilters();
    userOrder = .def;
    userKind = .all;
    articleOrder = .totalrank;
    articleZone = .all;
  });

  Future<void> _time(DesktopSearchPublicationTime time) async {
    if (time != .custom) {
      setState(() => video = video.copyWith(time: time));
      return;
    }
    final existing = video.range;
    final dates = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2009, 6, 26),
      lastDate: DateTime.now(),
      initialDateRange: existing == null
          ? null
          : DateTimeRange(start: existing.start, end: existing.end),
    );
    if (!mounted || dates == null) return;
    setState(
      () => video = video.copyWith(
        time: .custom,
        range: (start: dates.start, end: dates.end),
      ),
    );
  }

  Widget _choices<T>(
    String title,
    List<T> options,
    T active,
    String Function(T) label,
    ValueChanged<T> choose,
  ) {
    final colors = ColorScheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final value in options)
                Semantics(
                  selected: active == value,
                  child: Material(
                    color: (active == value ? colors.primary : colors.onSurface)
                        .withValues(alpha: active == value ? .14 : .05),
                    shape: StadiumBorder(
                      side: BorderSide(
                        color: active == value
                            ? colors.primary.withValues(alpha: .34)
                            : Colors.transparent,
                      ),
                    ),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () => choose(value),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Text(
                          label(value),
                          style: TextStyle(
                            fontSize: 14,
                            color: active == value
                                ? colors.primary
                                : colors.onSurface,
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

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return SafeArea(
      top: false,
      child: FractionallySizedBox(
        widthFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .80,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Row(
                  children: [
                    GlassSurface(
                      radius: 24,
                      level: GlassLevel.light,
                      child: IconButton(
                        tooltip: l.commonCancel,
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        l.searchFilter,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    GlassSurface(
                      radius: 24,
                      level: GlassLevel.light,
                      child: IconButton(
                        tooltip: l.commonConfirm,
                        onPressed: () =>
                            Navigator.pop<VoidCallback>(context, _apply),
                        icon: Icon(
                          Icons.check_rounded,
                          color: ColorScheme.of(context).primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (c is SearchVideoController) ...[
                        _choices(
                          l.searchPublishedTime,
                          DesktopSearchPublicationTime.values,
                          video.time,
                          (value) {
                            if (value == .custom && video.range != null) {
                              final fmt = DateFormatUtils.longFormat;
                              return '${fmt.format(video.range!.start)} – ${fmt.format(video.range!.end)}';
                            }
                            return value.label(l);
                          },
                          _time,
                        ),
                        _choices(
                          l.searchContentDuration,
                          VideoDurationType.values,
                          video.duration,
                          (v) => v.localizedLabel(l),
                          (v) => setState(
                            () => video = video.copyWith(duration: v),
                          ),
                        ),
                        _choices(
                          l.searchContentZone,
                          VideoZoneType.values,
                          video.zone,
                          (v) => v.localizedLabel(l),
                          (v) =>
                              setState(() => video = video.copyWith(zone: v)),
                        ),
                      ] else if (c is SearchUserController) ...[
                        _choices(
                          l.searchUserSort,
                          UserOrderType.values,
                          userOrder,
                          (v) => v.localizedLabel(l),
                          (v) => setState(() => userOrder = v),
                        ),
                        _choices(
                          l.searchUserType,
                          UserType.values,
                          userKind,
                          (v) => v.localizedLabel(l),
                          (v) => setState(() => userKind = v),
                        ),
                      ] else if (c is SearchArticleController) ...[
                        _choices(
                          l.commonSort,
                          ArticleOrderType.values,
                          articleOrder,
                          (v) => v.localizedLabel(l),
                          (v) => setState(() => articleOrder = v),
                        ),
                        _choices(
                          l.searchZone,
                          ArticleZoneType.values,
                          articleZone,
                          (v) => v.localizedLabel(l),
                          (v) => setState(() => articleZone = v),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              TextButton(onPressed: _reset, child: Text(l.settingsReset)),
            ],
          ),
        ),
      ),
    );
  }
}
