import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

enum ConfirmAction { confirm, delete, clear }

Future<bool> showConfirmDialog({
  ConfirmAction actionType = ConfirmAction.confirm,
  required BuildContext context,
  required Widget title,
  Widget? content,
  // @Deprecated('use `bool result = await showConfirmDialog()` instead')
  VoidCallback? onConfirm,
}) async {
  return await showGlassDialog<bool>(
        context: context,
        builder: (context) {
          final colors = ColorScheme.of(context);
          Widget action(bool confirm) {
            final tint = confirm
                ? (actionType == ConfirmAction.confirm
                      ? colors.primary
                      : colors.error)
                : colors.onSurface;
            return Expanded(
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: tint,
                  backgroundColor: tint.withValues(alpha: confirm ? .16 : .065),
                  shape: const StadiumBorder(),
                  minimumSize: const Size(0, 44),
                  side: BorderSide(
                    color: tint.withValues(alpha: .18),
                    width: .7,
                  ),
                ),
                onPressed: () {
                  Navigator.of(context).pop(confirm);
                  if (confirm) onConfirm?.call();
                },
                child: Text(
                  confirm
                      ? switch (actionType) {
                          ConfirmAction.confirm => context.l10n.commonConfirm,
                          ConfirmAction.delete => context.l10n.commonDelete,
                          ConfirmAction.clear => context.l10n.commonClear,
                        }
                      : context.l10n.commonCancel,
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          return AlertDialog(
            title: Row(
              spacing: 10,
              children: [
                Icon(Icons.info_outline_rounded, color: colors.primary),
                Flexible(child: title),
              ],
            ),
            content: content,
            actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            actions: [
              Row(spacing: 12, children: [action(false), action(true)]),
            ],
          );
        },
      ) ??
      false;
}

Widget _statusItem({
  required bool enabled,
  required String text,
  required VoidCallback onTap,
}) {
  return ListTile(
    dense: true,
    enabled: enabled,
    title: Padding(
      padding: const EdgeInsets.only(left: 10),
      child: Text(
        text,
        style: const TextStyle(fontSize: 14),
      ),
    ),
    trailing: !enabled ? const Icon(size: 22, Icons.check) : null,
    onTap: onTap,
  );
}

void showPgcFollowDialog({
  required BuildContext context,
  required String type,
  required int followStatus,
  required ValueChanged<int> onUpdateStatus,
}) {
  final l10n = context.l10n;
  showGlassDialog(
    context: context,
    builder: (context) => SimpleDialog(
      clipBehavior: Clip.hardEdge,
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        ...[
          (followStatus: 3, title: l10n.videoStatusWatched),
          (followStatus: 2, title: l10n.videoStatusWatching),
          (followStatus: 1, title: l10n.videoStatusWantToWatch),
        ].map(
          (item) => _statusItem(
            enabled: followStatus != item.followStatus,
            text: l10n.videoMarkAs(item.title),
            onTap: () {
              Get.back();
              onUpdateStatus(item.followStatus);
            },
          ),
        ),
        ListTile(
          dense: true,
          title: Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Text(
              l10n.videoCancelFollowingType(type),
              style: const TextStyle(fontSize: 14),
            ),
          ),
          onTap: () {
            Get.back();
            onUpdateStatus(-1);
          },
        ),
      ],
    ),
  );
}
