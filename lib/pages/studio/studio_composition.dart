part of 'studio_editor.dart';

extension _Composition on _StudioEditorState {
  bool _isSelected(String id) =>
      _multi ? _selected.contains(id) : _selection == id;
  int get _spacing =>
      _dragGap ?? draft.gap(area) ?? (area == StudioArea.sidebar ? 8 : 0);
  StudioGroup get _root => draft.tree(StudioArea.home);

  void _insert(String id, String? target, {bool after = false}) {
    if (id == target ||
        (!items.contains(id) && items.length >= StudioLayout.maxItems)) {
      return;
    }
    final next = items.toList()..remove(id);
    if (area != StudioArea.home) {
      next.insert(
        target == null ? next.length : next.indexOf(target) + (after ? 1 : 0),
        id,
      );
      _change(draft.withItems(area, next));
    } else {
      // Required sections must stay at the root, even if the drop target is
      // inside a horizontal row. Move across that row as a whole.
      final root = _root;
      final topLevel = root.children.firstWhere(
        (e) => e == target || (e is StudioGroup && e.leaves.contains(target)),
        orElse: () => 'feed',
      );
      final group = target == null ? null : root.enclosing(target);
      final destination =
          area.requiredItems.contains(id) ||
              (group != null &&
                  group.horizontal &&
                  group.children.length >= 3 &&
                  !group.children.contains(id))
          ? topLevel
          : target ?? 'feed';
      StudioGroup place(StudioGroup parent) {
        final nodes = <Object>[];
        for (final child in parent.children) {
          if (child == id) continue;
          if (child == destination && !after) nodes.add(id);
          if (child is StudioGroup) {
            final branch = place(child);
            if (branch.children.length < 2) {
              nodes.addAll(branch.children);
            } else {
              nodes.add(branch);
            }
          } else {
            nodes.add(child);
          }
          if (child == destination && after) nodes.add(id);
        }
        return StudioGroup(horizontal: parent.horizontal, children: nodes);
      }

      _change(draft.withTree(place(root)));
    }
    _selectBlockAfterEdit(id);
  }

  void _toggle(String id) {
    if (!items.contains(id)) {
      _insert(id, area == StudioArea.home ? 'feed' : null);
    } else if (!area.requiredItems.contains(id)) {
      _clearSelection();
      _change(
        area == StudioArea.home
            ? draft.withTree(
                _root.transform((node) => node == id ? [] : [node]),
              )
            : draft.withItems(area, items.where((e) => e != id)),
      );
    }
  }

  String _copyId(String id, Set<String> used) {
    final kind = StudioLayout.kind(id);
    var n = 1;
    while (!used.add('$kind#$n')) {
      n++;
    }
    return '$kind#$n';
  }

  void _copyBlock() {
    final id = _selection;
    if (id == null || !StudioLayout.repeatable(area, id)) return;
    _insert(_copyId(id, items.toSet()), id, after: true);
  }

  // Keep any fully selected rows intact. This allows a second grouping
  // operation to nest an existing horizontal row in a vertical stack.
  List<Object> _units(StudioGroup root) {
    final result = <Object>[];
    for (final branch in root.children) {
      if (branch is StudioGroup) {
        if (branch.leaves.every(_selected.contains)) {
          result.add(branch);
        } else {
          result.addAll(_units(branch));
        }
      } else if (_selected.contains(branch)) {
        result.add(branch);
      }
    }
    return result;
  }

  StudioLayout? _group(bool horizontal) {
    if (_selected.length < 2) return null;
    final root = _root;
    final units = _units(root);
    if (units.length < 2 || (horizontal && units.length > 3)) return null;
    final merged = StudioGroup(horizontal: horizontal, children: units);
    if (merged.depth > 4) return null;
    // Promote partial selections before grouping to avoid a new group
    // inheriting constraints from a previous row.
    final anchor = root.children.indexWhere(
      (node) => node is StudioGroup
          ? node.leaves.any(_selected.contains)
          : _selected.contains(node),
    );
    if (anchor < 0) return null;
    final remaining = root.transform(
      (node) => units.contains(node) ? [] : [node],
    );
    final nodes = remaining.children.toList()..insert(anchor, merged);
    return draft.withTree(StudioGroup(horizontal: false, children: nodes));
  }

  void _ungroup() {
    final root = _root;
    final group = root.enclosing(_selection!);
    if (group == null) return;
    final next = root.transform(
      (node) => node == group ? group.children : [node],
    );
    final layout = draft.withTree(next);
    if (!identical(layout, draft)) {
      _change(layout);
    } else {
      // Expanding a nested row may exceed its parent's three-column cap.
      final parent = root.children.firstWhere(
        (node) => node is StudioGroup && node.leaves.contains(_selection),
      );
      _change(
        draft.withTree(
          root.transform(
            (node) =>
                node == parent ? (parent as StudioGroup).children : [node],
          ),
        ),
      );
    }
  }

  Widget _compositionTools() {
    final home = area == StudioArea.home;
    final horizontal = _multi ? _group(true) : null;
    final vertical = _multi ? _group(false) : null;
    final canCopy =
        _selection != null &&
        items.length < StudioLayout.maxItems &&
        StudioLayout.repeatable(area, _selection!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: Row(
            children: [
              const Text('间距', style: TextStyle(fontWeight: FontWeight.w600)),
              Expanded(
                child: Slider(
                  key: const ValueKey('studio-gap'),
                  value: _spacing.toDouble(),
                  max: 32,
                  divisions: 32,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 12,
                  ),
                  onChanged: (value) => _redraw(() => _dragGap = value.round()),
                  onChangeEnd: (value) {
                    _redraw(() => _dragGap = null);
                    _change(draft.withGap(area, value.round()));
                  },
                ),
              ),
              Text('$_spacing', style: TextStyle(color: colors.primary)),
            ],
          ),
        ),
        if (home || canCopy)
          Wrap(
            children: [
              if (home)
                IconButton(
                  tooltip: _multi ? '完成多选' : '多选',
                  isSelected: _multi,
                  onPressed: () => _redraw(() {
                    _multi = !_multi;
                    _selected.clear();
                    if (_multi &&
                        _selection != null &&
                        !area.requiredItems.contains(_selection)) {
                      _selected.add(_selection!);
                    }
                    _selection = null;
                  }),
                  icon: Icon(
                    _multi ? Icons.done_rounded : Icons.checklist_rounded,
                    size: 19,
                  ),
                ),
              if (_multi) ...[
                IconButton(
                  tooltip: '横向组合',
                  onPressed: horizontal == null
                      ? null
                      : () {
                          final first = _selected.first;
                          _change(horizontal);
                          _selectBlockAfterEdit(first);
                        },
                  icon: const Icon(Icons.view_column_outlined, size: 19),
                ),
                IconButton(
                  tooltip: '纵向组合',
                  onPressed: vertical == null
                      ? null
                      : () {
                          final first = _selected.first;
                          _change(vertical);
                          _selectBlockAfterEdit(first);
                        },
                  icon: const Icon(Icons.view_agenda_outlined, size: 19),
                ),
              ] else ...[
                if (canCopy)
                  IconButton(
                    tooltip: '复制组件',
                    onPressed: _copyBlock,
                    icon: const Icon(Icons.copy_rounded, size: 18),
                  ),
                if (home &&
                    _selection != null &&
                    _root.enclosing(_selection!) != null)
                  IconButton(
                    tooltip: '取消组合',
                    onPressed: _ungroup,
                    icon: const Icon(Icons.grid_off_rounded, size: 18),
                  ),
              ],
            ],
          ),
      ],
    );
  }
}
