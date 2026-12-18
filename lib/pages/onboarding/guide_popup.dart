import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';

/// Secondary editors share the guide's rounded surface and keyboard dismissal.
/// Supply a bounded, non-scrolling child for lists with their own scroll view.
Future<T?> showGuidePopup<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
  double width = 460,
  double? height,
  bool scrollable = true,
  bool barrierDismissible = true,
}) => showGeneralDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  barrierColor: ColorScheme.of(context).scrim.withValues(alpha: .28),
  transitionDuration: DesktopMotion.durationOf(context),
  transitionBuilder: (context, animation, _, child) =>
      DesktopMotion.transition(context, animation, child, scale: .96),
  pageBuilder: (context, _, _) {
    final colors = ColorScheme.of(context);
    return SafeArea(
      child: AnimatedPadding(
        padding: MediaQuery.viewInsetsOf(context) + const EdgeInsets.all(16),
        duration: DesktopMotion.durationOf(context),
        curve: DesktopMotion.curve,
        child: Center(
          child: MediaQuery.removeViewInsets(
            context: context,
            removeBottom: true,
            child: SizedBox(
              width: width,
              height: height,
              child: Material(
                key: const ValueKey('guide-popup'),
                elevation: 12,
                shadowColor: colors.shadow.withValues(alpha: .24),
                color: colors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                  side: BorderSide(
                    color: colors.outlineVariant.withValues(alpha: .65),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 12, 10, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          IconButton(
                            tooltip: context.l10n.commonClose,
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.close_rounded, size: 20),
                          ),
                        ],
                      ),
                    ),
                    if (scrollable)
                      Flexible(
                        child: SingleChildScrollView(
                          primary: false,
                          padding: const EdgeInsets.fromLTRB(22, 6, 22, 20),
                          child: Builder(builder: builder),
                        ),
                      )
                    else
                      Expanded(child: Builder(builder: builder)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  },
);
