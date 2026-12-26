import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

/// A sheet already follows the keyboard through ChatBottomPanelContainer.
/// The editor owns only the bottom safe area, never an extra keyboard inset.
class MobileComposer extends StatelessWidget {
  const MobileComposer({
    super.key,
    required this.title,
    required this.action,
    required this.close,
    required this.publish,
    required this.busy,
    required this.editor,
    required this.tools,
    required this.panel,
    this.accessory,
    this.openDrafts,
  });

  final String title, action;
  final VoidCallback close;
  final VoidCallback? publish, openDrafts;
  final bool busy;
  final List<Widget> editor, tools;
  final Widget panel;
  final Widget? accessory;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final profile = Pref.userInfoCache;
    final current = profile?.mid == Accounts.main.mid ? profile : null;
    final text = Theme.of(context).textTheme;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !busy) close();
      },
      child: Material(
        color: colors.surface,
        child: AbsorbPointer(
          absorbing: busy,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                child: Row(
                  children: [
                    GlassSurface(
                      radius: 30,
                      child: IconButton(
                        onPressed: close,
                        icon: const Icon(Icons.close_rounded),
                        tooltip: context.l10n.commonClose,
                      ),
                    ),
                    if (openDrafts != null)
                      IconButton(
                        onPressed: openDrafts,
                        tooltip: context.l10n.feedDrafts,
                        icon: const Icon(Icons.drafts_outlined, size: 22),
                      ),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width * .32,
                      ),
                      child: FilledButton.tonal(
                        onPressed: busy ? null : publish,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(78, 42),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        child: busy
                            ? const GlassMotion.ring()
                            : Text(
                                action,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    Row(
                      children: [
                        NetworkImgLayer(
                          src: current?.face,
                          width: 44,
                          height: 44,
                          type: .avatar,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            current?.uname ?? context.l10n.navigationMe,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (accessory != null)
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: accessory!,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    ...editor,
                  ],
                ),
              ),
              SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(14, 6, 14, 8),
                child: GlassSurface(
                  radius: 34,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 5,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: tools,
                  ),
                ),
              ),
              panel,
            ],
          ),
        ),
      ),
    );
  }
}

InputDecoration composeDecoration(BuildContext context, String hint) =>
    InputDecoration(
      hintText: hint,
      filled: false,
      isDense: true,
      hintStyle: TextStyle(
        color: Theme.of(context).colorScheme.onSurfaceVariant
            .withValues(alpha: .7),
      ),
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      contentPadding: const EdgeInsets.symmetric(vertical: 6),
    );
