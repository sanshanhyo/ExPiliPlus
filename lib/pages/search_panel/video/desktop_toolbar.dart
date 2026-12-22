import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion_surface.dart';
import 'package:ex_piliplus/models/common/search/video_search_type.dart';
import 'package:ex_piliplus/pages/rcmd/widgets/desktop_feed_layout.dart';
import 'package:ex_piliplus/pages/search/widgets/search_text.dart';
import 'package:ex_piliplus/pages/search_panel/video/controller.dart';
import 'package:ex_piliplus/pages/search_panel/video/desktop_filters.dart';
import 'package:ex_piliplus/pages/search_panel/video/desktop_preferences.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class DesktopSearchToolbar extends StatelessWidget {
  const DesktopSearchToolbar({super.key, required this.controller});

  final SearchVideoController controller;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final text = context.l10n;
    return Material(
      color: colors.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 3, 14, 5),
        child: Obx(() {
          final order = controller.selectedType.value;
          final filters = controller.desktopFilters.value;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        spacing: 3,
                        children: [
                          for (final option in ArchiveFilterType.values)
                            Semantics(
                              selected: order == option,
                              button: true,
                              child: SearchText(
                                text: option.localizedLabel(text),
                                bgColor: order == option
                                    ? colors.secondaryContainer
                                    : Colors.transparent,
                                textColor: order == option
                                    ? colors.onSecondaryContainer
                                    : colors.onSurfaceVariant,
                                maxLines: 1,
                                fontSize: 13,
                                onTap: (_) =>
                                    controller.selectDesktopOrder(option),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _DesktopFilterButton(
                    filters: filters,
                    onApply: controller.applyDesktopFilters,
                  ),
                  const _DesktopLayoutButton(),
                ],
              ),
              if (filters.hasTime ||
                  filters.duration != .all ||
                  filters.zone != .all)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      spacing: 7,
                      children: [
                        if (filters.hasTime)
                          _condition(
                            _dateLabel(context, filters),
                            () => controller.applyDesktopFilters(
                              filters.copyWith(time: .all),
                            ),
                          ),
                        if (filters.duration != .all)
                          _condition(
                            filters.duration.localizedLabel(text),
                            () => controller.applyDesktopFilters(
                              filters.copyWith(duration: .all),
                            ),
                          ),
                        if (filters.zone != .all)
                          _condition(
                            filters.zone.localizedLabel(text),
                            () => controller.applyDesktopFilters(
                              filters.copyWith(zone: .all),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        }),
      ),
    );
  }

  static Widget _condition(String label, VoidCallback onDeleted) => InputChip(
    visualDensity: VisualDensity.compact,
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    deleteIcon: const Icon(Icons.close, size: 14),
    label: Text(label),
    onDeleted: onDeleted,
  );
}

String _dateLabel(BuildContext context, DesktopSearchFilters filters) {
  final range = filters.range;
  if (filters.time != .custom || range == null) {
    return filters.time.label(context.l10n);
  }
  final format = DateFormatUtils.longFormat;
  return '${format.format(range.start)} – ${format.format(range.end)}';
}

class _DesktopLayoutButton extends StatelessWidget {
  const _DesktopLayoutButton();

  @override
  Widget build(BuildContext context) {
    final preferences = DesktopSearchPreferences.instance;
    final locale = Localizations.localeOf(context);
    final chinese = locale.languageCode == 'zh';
    final traditional =
        locale.scriptCode == 'Hant' || locale.countryCode == 'TW';
    return ValueListenableBuilder(
      valueListenable: preferences,
      builder: (context, display, _) => SizedBox(
        width: 36,
        height: 36,
        child: glassPopupButton<Object>(
          padding: EdgeInsets.zero,
          tooltip: chinese
              ? traditional
                    ? '版面與顯示密度'
                    : '布局与显示密度'
              : 'Layout and display density',
          color: ColorScheme.of(context).surfaceContainerHigh,
          popUpAnimationStyle: desktopPopupAnimationStyle(context),
          position: PopupMenuPosition.under,
          icon: Icon(
            display.list ? Icons.view_list_outlined : Icons.grid_view_outlined,
            size: 19,
          ),
          onSelected: (selection) {
            switch (selection) {
              case final bool list:
                preferences.selectLayout(list);
              case final DesktopFeedDensity density:
                preferences.selectDensity(density);
            }
          },
          itemBuilder: (context) => [
            CheckedPopupMenuItem(
              value: false,
              checked: !display.list,
              child: Text(chinese ? (traditional ? '格狀' : '网格') : 'Grid'),
            ),
            CheckedPopupMenuItem(
              value: true,
              checked: display.list,
              child: Text(chinese ? '列表' : 'List'),
            ),
            const PopupMenuDivider(),
            for (final density in DesktopFeedDensity.values)
              CheckedPopupMenuItem(
                value: density,
                checked: density == display.density,
                child: Text(density.label(context)),
              ),
          ],
        ),
      ),
    );
  }
}

class _DesktopFilterButton extends StatelessWidget {
  const _DesktopFilterButton({required this.filters, required this.onApply});

  final DesktopSearchFilters filters;
  final ValueChanged<DesktopSearchFilters> onApply;

  Future<void> _open(BuildContext context) async {
    final overlay = Navigator.of(context, rootNavigator: true).overlay;
    final overlayBox = overlay?.context.findRenderObject();
    final button = context.findRenderObject();
    if (overlayBox is! RenderBox || button is! RenderBox) return;
    final origin = button.localToGlobal(Offset.zero, ancestor: overlayBox);
    final anchor = origin & button.size;
    final selection = await showGeneralDialog<DesktopSearchFilters>(
      context: context,
      barrierColor: Colors.transparent,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      transitionDuration: DesktopMotion.durationOf(context),
      pageBuilder: (context, animation, _) => CustomSingleChildLayout(
        delegate: _DesktopFilterPosition(anchor),
        child: DesktopMotion.transition(
          context,
          animation,
          _DesktopFilterPopup(initial: filters),
          alignment: Alignment.topRight,
        ),
      ),
    );
    if (selection != null && context.mounted) onApply(selection);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 36,
    height: 36,
    child: IconButton(
      padding: EdgeInsets.zero,
      tooltip: context.l10n.searchFilter,
      onPressed: () => _open(context),
      icon: const Icon(Icons.filter_list, size: 20),
    ),
  );
}

class _DesktopFilterPosition extends SingleChildLayoutDelegate {
  const _DesktopFilterPosition(this.anchor);

  static const _edge = 8.0;
  static const _gap = 5.0;

  final Rect anchor;

  bool _opensBelow(Size size) =>
      size.height - anchor.bottom >= anchor.top || anchor.top < 180;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final size = constraints.biggest;
    final width = math.min(500.0, math.max(0.0, size.width - 2 * _edge));
    final available = _opensBelow(size)
        ? size.height - anchor.bottom
        : anchor.top;
    return BoxConstraints(
      minWidth: width,
      maxWidth: width,
      maxHeight: math.min(560.0, math.max(0.0, available - _gap - _edge)),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(
    (anchor.right - childSize.width).clamp(
      _edge,
      math.max(_edge, size.width - childSize.width - _edge),
    ),
    _opensBelow(size)
        ? anchor.bottom + _gap
        : anchor.top - _gap - childSize.height,
  );

  @override
  bool shouldRelayout(_DesktopFilterPosition oldDelegate) =>
      anchor != oldDelegate.anchor;
}

class _DesktopFilterPopup extends StatefulWidget {
  const _DesktopFilterPopup({required this.initial});

  final DesktopSearchFilters initial;

  @override
  State<_DesktopFilterPopup> createState() => _DesktopFilterPopupState();
}

class _DesktopFilterPopupState extends State<_DesktopFilterPopup> {
  late DesktopSearchFilters _draft = widget.initial;

  Future<void> _selectDates() async {
    final previous = _draft.range;
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2009, 6, 26),
      lastDate: DateTime.now(),
      initialDateRange: previous == null
          ? null
          : DateTimeRange(start: previous.start, end: previous.end),
    );
    if (!mounted || range == null) return;
    setState(() {
      _draft = _draft.copyWith(
        time: .custom,
        range: (start: range.start, end: range.end),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    final chinese = locale.languageCode == 'zh';
    final traditional =
        locale.scriptCode == 'Hant' || locale.countryCode == 'TW';
    return Material(
      key: const ValueKey('desktop-search-filter-popup'),
      color: colors.surfaceContainerHigh,
      elevation: 10,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.55)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(15, 14, 15, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 14,
                children: [
                  _group(
                    l10n.searchPublishedTime,
                    [
                      for (final time in DesktopSearchPublicationTime.values)
                        _option(
                          label: time == .custom && _draft.time == .custom
                              ? _dateLabel(context, _draft)
                              : time.label(l10n),
                          active: _draft.time == time,
                          onSelected: time == .custom
                              ? _selectDates
                              : () => setState(() {
                                  _draft = _draft.copyWith(time: time);
                                }),
                        ),
                    ],
                  ),
                  _group(
                    l10n.searchContentDuration,
                    [
                      for (final duration in VideoDurationType.values)
                        _option(
                          label: duration.localizedLabel(l10n),
                          active: duration == _draft.duration,
                          onSelected: () => setState(() {
                            _draft = _draft.copyWith(duration: duration);
                          }),
                        ),
                    ],
                  ),
                  _group(
                    l10n.searchContentZone,
                    [
                      for (final zone in VideoZoneType.values)
                        _option(
                          label: zone.localizedLabel(l10n),
                          active: zone == _draft.zone,
                          onSelected: () => setState(() {
                            _draft = _draft.copyWith(zone: zone);
                          }),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => setState(() {
                    _draft = const DesktopSearchFilters();
                  }),
                  child: Text(chinese ? (traditional ? '重設' : '重置') : 'Reset'),
                ),
                const SizedBox(width: 5),
                FilledButton.tonal(
                  onPressed: () => Navigator.of(context).pop(_draft),
                  child: Text(l10n.commonConfirm),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _group(String label, List<Widget> items) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 6,
    children: [
      Text(label, style: Theme.of(context).textTheme.labelLarge),
      Wrap(spacing: 6, runSpacing: 4, children: items),
    ],
  );

  static Widget _option({
    required String label,
    required bool active,
    required VoidCallback onSelected,
  }) => ChoiceChip(
    label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    selected: active,
    showCheckmark: false,
    onSelected: (_) => onSelected(),
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    visualDensity: VisualDensity.compact,
  );
}
