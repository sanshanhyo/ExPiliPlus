import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';

/// A single menu entry with independently focusable actions. Selecting one
/// returns its callback to the gear menu, so that menu closes before a dialog
/// opens and the player route underneath it is never popped.
class DesktopPlayerQuickActions extends PopupMenuEntry<VoidCallback> {
  const DesktopPlayerQuickActions({
    super.key,
    required this.actions,
    required this.onEdit,
  });

  final List<
    ({String id, String title, IconData icon, bool active, VoidCallback? run})
  >
  actions;
  final VoidCallback onEdit;

  @override
  double get height => 36 + 56 * (actions.length / 4).ceilToDouble();

  @override
  bool represents(VoidCallback? value) => false;

  @override
  State<DesktopPlayerQuickActions> createState() =>
      _DesktopPlayerQuickActionsState();
}

class _DesktopPlayerQuickActionsState extends State<DesktopPlayerQuickActions> {
  void _select(VoidCallback action) {
    Navigator.of(context).pop<VoidCallback>(action);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SizedBox(
      width: 288,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.l10n.playerQuickActions,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TextButton(
                  key: const ValueKey('desktop-edit-player-actions'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () => _select(widget.onEdit),
                  child: Text(context.l10n.playerQuickActionsEdit),
                ),
              ],
            ),
            if (widget.actions.isNotEmpty)
              LayoutBuilder(
                builder: (context, constraints) {
                  final scale = MediaQuery.textScalerOf(context).scale(11) / 11;
                  final count = (constraints.maxWidth / (66 * scale))
                      .floor()
                      .clamp(1, 4);
                  return Wrap(
                    runSpacing: 4,
                    children: [
                      for (final action in widget.actions)
                        SizedBox(
                          width: constraints.maxWidth / count,
                          child: Tooltip(
                            message: action.run == null
                                ? '${action.title} · ${context.l10n.playerQuickActionsUnavailable}'
                                : action.title,
                            child: TextButton(
                              key: ValueKey('desktop-quick-${action.id}'),
                              style: TextButton.styleFrom(
                                foregroundColor: action.active
                                    ? colors.primary
                                    : colors.onSurface,
                                backgroundColor: action.active
                                    ? colors.secondaryContainer
                                    : null,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                  horizontal: 2,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              onPressed: action.run == null
                                  ? null
                                  : () => _select(action.run!),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(action.icon, size: 19),
                                  const SizedBox(height: 5),
                                  Text(
                                    action.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      height: 1.2,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
