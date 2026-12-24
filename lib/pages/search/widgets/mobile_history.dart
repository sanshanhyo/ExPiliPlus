import 'package:ex_piliplus/common/widgets/dialog/dialog.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/sliver_wrap.dart';
import 'package:ex_piliplus/pages/search/controller.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

enum _Action { pin, select, delete }

class MobileHistorySection extends StatefulWidget {
  const MobileHistorySection({super.key, required this.search});
  final SSearchController search;

  @override
  State<MobileHistorySection> createState() => _MobileHistorySectionState();
}

class _MobileHistorySectionState extends State<MobileHistorySection> {
  bool expanded = false;
  bool editing = false;
  final selected = <String>{};
  static const _gap = 8.0;
  static const _style = TextStyle(fontSize: 14, fontWeight: FontWeight.w500);

  void _toggle(String word) {
    setState(() {
      if (!selected.remove(word)) selected.add(word);
    });
  }

  void _endEdit() => setState(() {
    editing = false;
    selected.clear();
  });

  Future<void> _removeSelected() async {
    final deleting = selected.toSet();
    if (deleting.isEmpty) return;
    final confirmed = await showConfirmDialog(
      context: context,
      title: Text(context.l10n.searchDeleteSelectionConfirm),
      actionType: ConfirmAction.delete,
    );
    if (!mounted || !confirmed) return;
    _endEdit();
    await widget.search.removeHistory(deleting);
  }

  Future<void> _menu(BuildContext anchor, String word) async {
    final rect = anchor.findRenderObject()! as RenderBox;
    final frame =
        Navigator.of(anchor).overlay!.context.findRenderObject()! as RenderBox;
    final origin = rect.localToGlobal(Offset.zero, ancestor: frame);
    final l = context.l10n;
    final pinned = widget.search.isPinned(word);
    PopupMenuItem<_Action> item(_Action action, IconData icon, String text) {
      final color = action == _Action.delete
          ? ColorScheme.of(context).error
          : null;
      return PopupMenuItem(
        value: action,
        child: Row(
          children: [
            Icon(icon, size: 19, color: color),
            const SizedBox(width: 10),
            Flexible(
              child: Text(text, style: TextStyle(color: color)),
            ),
          ],
        ),
      );
    }

    final action = await showGlassMenu<_Action>(
      context: anchor,
      position: RelativeRect.fromRect(
        Rect.fromLTWH(
          origin.dx,
          origin.dy + rect.size.height,
          rect.size.width,
          0,
        ),
        Offset.zero & frame.size,
      ),
      items: [
        item(
          _Action.pin,
          pinned ? Icons.push_pin : Icons.push_pin_outlined,
          pinned ? l.commonUnpin : l.commonPin,
        ),
        item(_Action.select, Icons.checklist_rounded, l.commonMultiSelect),
        item(_Action.delete, Icons.delete_outline_rounded, l.commonDelete),
      ],
    );
    if (!mounted || !widget.search.historyList.contains(word)) return;
    switch (action) {
      case _Action.pin:
        await widget.search.togglePin(word);
      case _Action.select:
        setState(() {
          editing = true;
          selected.add(word);
        });
      case _Action.delete:
        await widget.search.removeHistory({word});
      case null:
        break;
    }
  }

  // Measure only the visible preview. Expanded histories are lazy slivers.
  int _previewLength(List<String> words, Set<String> pins, double width) {
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    );
    try {
      final style = DefaultTextStyle.of(context).style.merge(_style);
      var rows = 1;
      var x = 0.0;
      for (var i = 0; i < words.length; i++) {
        painter
          ..text = TextSpan(text: words[i], style: style)
          ..layout(maxWidth: width);
        final size =
            (painter.width.ceil() + 28 + (pins.contains(words[i]) ? 20 : 0))
                .clamp(0, width);
        if (x > 0 && x + size > width) {
          if (++rows > 3) return i;
          x = 0;
        }
        x += size + _gap;
      }
      return words.length;
    } finally {
      painter.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    if (!widget.search.recordSearchHistory.value) {
      return const SliverToBoxAdapter();
    }
    final words = widget.search.orderedHistory;
    if (words.isEmpty) return const SliverToBoxAdapter();
    final pins = widget.search.pinnedHistory;
    final colors = ColorScheme.of(context);
    final l = context.l10n;
    final height = 24 + MediaQuery.textScalerOf(context).scale(15);
    // Sliver constraints change on every scroll. Only measure a new preview
    // when the available width, text scale or search data changes.
    double? measuredWidth;
    var preview = 0;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          if (measuredWidth != constraints.crossAxisExtent) {
            measuredWidth = constraints.crossAxisExtent;
            preview = _previewLength(words, pins, constraints.crossAxisExtent);
          }
          final more = preview < words.length;
          return SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        editing
                            ? l.commonSelectedCount(selected.length)
                            : l.searchRecentTerms,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (editing) ...[
                      IconButton(
                        tooltip: selected.length == words.length
                            ? l.commonCancelSelection
                            : l.commonSelectAll,
                        onPressed: () => setState(() {
                          if (selected.length == words.length) {
                            selected.clear();
                          } else {
                            selected.addAll(words);
                          }
                        }),
                        icon: const Icon(Icons.select_all_rounded, size: 21),
                      ),
                      IconButton(
                        tooltip: l.commonDelete,
                        color: colors.error,
                        onPressed: selected.isEmpty ? null : _removeSelected,
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 21,
                        ),
                      ),
                      IconButton(
                        tooltip: l.commonDone,
                        onPressed: _endEdit,
                        icon: const Icon(Icons.done_rounded, size: 22),
                      ),
                    ] else ...[
                      IconButton(
                        tooltip: l.commonMultiSelect,
                        onPressed: () => setState(() => editing = true),
                        icon: const Icon(Icons.checklist_rounded, size: 21),
                      ),
                      if (more)
                        IconButton(
                          tooltip: expanded ? l.commonCollapse : l.commonExpand,
                          onPressed: () => setState(() => expanded = !expanded),
                          icon: Icon(
                            expanded ? Icons.expand_less : Icons.expand_more,
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              SliverFixedWrap(
                mainAxisExtent: height,
                spacing: _gap,
                runSpacing: _gap,
                delegate: SliverChildBuilderDelegate(
                  childCount: editing || expanded ? words.length : preview,
                  (_, i) => Builder(
                    builder: (context) {
                      final word = words[i];
                      final pinned = pins.contains(word);
                      final active = editing ? selected.contains(word) : pinned;
                      final tint = active ? colors.primary : colors.onSurface;
                      return Semantics(
                        selected: editing ? active : null,
                        button: true,
                        child: Material(
                          color: tint.withValues(alpha: active ? .14 : .055),
                          shape: StadiumBorder(
                            side: BorderSide(
                              width: .7,
                              color: tint.withValues(alpha: active ? .26 : .09),
                            ),
                          ),
                          child: InkWell(
                            customBorder: const StadiumBorder(),
                            onTap: () => editing
                                ? _toggle(word)
                                : widget.search.onClickKeyword(word),
                            onLongPress: editing
                                ? null
                                : () => _menu(context, word),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (pinned || editing) ...[
                                    Icon(
                                      editing
                                          ? (active
                                                ? Icons.check_circle_rounded
                                                : Icons.circle_outlined)
                                          : Icons.push_pin_rounded,
                                      size: 15,
                                      color: tint,
                                    ),
                                    const SizedBox(width: 5),
                                  ],
                                  Flexible(
                                    child: Text(
                                      word,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: _style.copyWith(color: tint),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  });
}
