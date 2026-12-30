import 'package:material_ui/material_ui.dart';
import 'package:yuri/models/common/account_type.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';

/// A draft contains only public IDs. Login credentials stay in Accounts.
class AccountSwitchDialog extends StatefulWidget {
  const AccountSwitchDialog({
    super.key,
    required this.assignments,
    required this.ids,
    this.mainName,
  });

  final List<int> assignments;
  final List<int> ids;
  final String? mainName;

  @override
  State<AccountSwitchDialog> createState() => _AccountSwitchDialogState();
}

class _AccountSwitchDialogState extends State<AccountSwitchDialog> {
  late final _draft = List.of(widget.assignments);
  int? get _shared =>
      _draft.every((id) => id == _draft.first) ? _draft.first : null;
  late bool _detailed = _shared == null;

  String _label(int id) {
    if (id == 0) return context.l10n.feedAnonymous;
    final name = widget.mainName;
    if (id == widget.assignments[AccountType.main.index] &&
        name != null &&
        name.isNotEmpty) {
      return '$name  (UID $id)';
    }
    return 'UID $id';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.settingsSwitchAccount,
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 16),
                    SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                          value: false,
                          label: Text(l10n.accountSwitchQuick),
                        ),
                        ButtonSegment(
                          value: true,
                          label: Text(l10n.accountSwitchDetailed),
                        ),
                      ],
                      selected: {_detailed},
                      onSelectionChanged: (values) =>
                          setState(() => _detailed = values.single),
                    ),
                    const SizedBox(height: 12),
                    if (_detailed)
                      for (final type in AccountType.values)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: DropdownButtonFormField<int>(
                            key: ValueKey(type),
                            initialValue: _draft[type.index],
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: type.localizedTitle(l10n),
                              border: const OutlineInputBorder(),
                            ),
                            items: [
                              for (final id in widget.ids)
                                DropdownMenuItem(
                                  value: id,
                                  child: Text(
                                    _label(id),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (id) {
                              if (id != null) {
                                setState(() => _draft[type.index] = id);
                              }
                            },
                          ),
                        )
                    else
                      for (final id in widget.ids)
                        ListTile(
                          key: ValueKey(id),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          selected: _shared == id,
                          selectedTileColor: colors.primaryContainer,
                          selectedColor: colors.onPrimaryContainer,
                          leading: Icon(
                            id == 0
                                ? Icons.person_off_outlined
                                : Icons.account_circle_outlined,
                          ),
                          title: Text(
                            _label(id),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: _shared == id
                              ? const Icon(Icons.check_rounded)
                              : null,
                          onTap: () => setState(
                            () => _draft.fillRange(0, _draft.length, id),
                          ),
                        ),
                    TextButton.icon(
                      onPressed: () => Navigator.pop(context, const <int>[]),
                      icon: const Icon(Icons.person_add_alt_1_outlined),
                      label: Text(l10n.commonLogin),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              child: OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(l10n.commonCancel),
                  ),
                  FilledButton(
                    onPressed: !_detailed && _shared == null
                        ? null
                        : () => Navigator.pop(context, List.of(_draft)),
                    child: Text(l10n.commonConfirm),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
