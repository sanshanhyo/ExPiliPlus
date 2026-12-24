import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/pages/search/controller.dart';
import 'package:ex_piliplus/pages/search/widgets/home_search_flight.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// One editor survives both the home Hero transition and the focus transition.
class MobileSearchHeader extends StatelessWidget {
  const MobileSearchHeader({
    super.key,
    required this.editing,
    required this.autofocus,
    required this.search,
    required this.leave,
    required this.clear,
    required this.toggleRecording,
    required this.manageHistory,
    this.flight,
  });
  final bool editing, autofocus;
  final SSearchController search;
  final VoidCallback leave, clear, toggleRecording, manageHistory;
  final HomeSearchFlight? flight;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final effects = VisualEffects.of(context);
    final duration = reduced ? Duration.zero : effects.duration(275);
    final hint = search.hintText ?? l.commonSearch;
    final input = Material(
      type: MaterialType.transparency,
      child: TextField(
        autofocus: autofocus,
        controller: search.controller,
        focusNode: search.searchFocusNode,
        textInputAction: TextInputAction.search,
        onChanged: search.onChange,
        onSubmitted: (_) => search.submit(),
        style: theme.textTheme.bodyLarge?.copyWith(fontSize: 17),
        decoration:
            const InputDecoration(
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 10),
            ).copyWith(
              hintText: hint,
              hintMaxLines: 1,
              prefixIcon: IconButton(
                tooltip: l.commonSearch,
                onPressed: () {
                  if (search.controller.text.isEmpty && !editing) {
                    search.searchFocusNode.requestFocus();
                  } else {
                    search.submit();
                  }
                },
                icon: Icon(
                  Icons.search_rounded,
                  size: 24,
                  color: colors.primary,
                ),
              ),
              suffixIcon: ValueListenableBuilder(
                valueListenable: search.controller,
                builder: (context, value, _) => value.text.isEmpty
                    ? const SizedBox.shrink()
                    : IconButton(
                        tooltip: l.commonClear,
                        onPressed: clear,
                        icon: const Icon(Icons.cancel_rounded, size: 18),
                      ),
              ),
            ),
      ),
    );
    final editor = flight?.wrap(input, hint: hint) ?? input;
    final compact = MediaQuery.sizeOf(context).height < 540;
    final height = compact ? 119.0 : 148.0;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: editing ? 1 : 0, end: editing ? 1 : 0),
      duration: duration,
      curve: Curves.easeInOutCubic,
      child: editor,
      builder: (context, t, field) {
        final h = height + (62 - height) * t;
        final y = h - (compact ? 60 : 68) + (compact ? 6 : 14) * t;
        final titleOpacity = (1 - t * 1.7).clamp(0.0, 1.0);
        return SizedBox(
          height: h,
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
              Positioned(
                top: 5 - 12 * t,
                left: 68,
                right: 68,
                height: 48,
                child: Opacity(
                  opacity: titleOpacity,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Semantics(
                        header: true,
                        child: Text(
                          l.commonSearch,
                          style: theme.textTheme.headlineLarge?.copyWith(
                            fontSize: 31,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.6,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: y,
                left: 18 + 46 * t,
                right: 18 + 46 * t,
                height: (compact ? 52.0 : 58.0) - (compact ? 6 : 12) * t,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(40),
                    boxShadow: [
                      if (effects.blur)
                        BoxShadow(
                          color: colors.primary.withValues(
                            alpha: .10 - .04 * t,
                          ),
                          blurRadius: 22,
                          offset: const Offset(0, 5),
                        ),
                    ],
                  ),
                  child: GlassSurface(
                    level: GlassLevel.light,
                    radius: 40,
                    color: Color.alphaBlend(
                      colors.primary.withValues(alpha: .025 + t * .055),
                      colors.surfaceContainerLowest,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(40),
                        border: Border.all(
                          color: colors.primary.withValues(
                            alpha: .04 + .36 * t,
                          ),
                        ),
                      ),
                      child: Center(child: field),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 14,
                top: 7,
                child: _Circle(
                  child: IconButton(
                    tooltip: l.commonBack,
                    onPressed: editing
                        ? leave
                        : () => Navigator.maybePop(context),
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 19,
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 14,
                top: 7,
                child: _Circle(
                  child: Obx(
                    () => search.showUidBtn.value && editing
                        ? IconButton(
                            tooltip: l.searchUserByUid,
                            icon: const Icon(Icons.person_search_outlined),
                            onPressed: () => Get.toNamed(
                              '/member?mid=${search.controller.text}',
                            ),
                          )
                        : _more(context),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _more(BuildContext context) {
    final l = context.l10n;
    final enabled = search.recordSearchHistory.value;
    PopupMenuEntry<VoidCallback> entry(
      IconData icon,
      String label,
      VoidCallback action,
    ) => PopupMenuItem(
      value: action,
      child: Row(
        spacing: 10,
        children: [
          Icon(icon, size: 20),
          Flexible(child: Text(label)),
        ],
      ),
    );
    return glassPopupButton<VoidCallback>(
      tooltip: l.commonActionsMenu,
      position: PopupMenuPosition.under,
      icon: Icon(
        enabled ? Icons.more_horiz_rounded : Icons.visibility_off_outlined,
        size: 22,
      ),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        entry(
          enabled ? Icons.history_toggle_off : Icons.history_rounded,
          enabled ? l.searchPauseRecording : l.searchResumeRecording,
          toggleRecording,
        ),
        entry(
          Icons.import_export_rounded,
          l.searchImportExportHistory,
          manageHistory,
        ),
        if (search.historyList.isNotEmpty)
          entry(
            Icons.delete_outline_rounded,
            l.commonClear,
            search.onClearHistory,
          ),
      ],
    );
  }
}

class _Circle extends StatelessWidget {
  const _Circle({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 46,
    child: GlassSurface(
      radius: 24,
      level: GlassLevel.light,
      child: Material(type: MaterialType.transparency, child: child),
    ),
  );
}
