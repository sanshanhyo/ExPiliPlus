import 'package:ex_piliplus/pages/home/widgets/desktop_search_bar.dart';
import 'package:ex_piliplus/utils/desktop_chrome.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart' show DragToMoveArea;

class DesktopDynamicsHeader extends StatelessWidget {
  const DesktopDynamicsHeader({
    super.key,
    required this.searchController,
    required this.searchFocus,
    required this.onCreate,
    this.onShowAll,
  });

  final TextEditingController searchController;
  final FocusNode searchFocus;
  final VoidCallback onCreate;
  final VoidCallback? onShowAll;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: DesktopChrome.headerHeight,
      child: Padding(
        padding: DesktopChrome.headerInsets.add(
          const EdgeInsets.symmetric(horizontal: 12),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final searchWidth = (constraints.maxWidth * 0.34)
                .clamp(144.0, 360.0)
                .toDouble();
            return Row(
              children: [
                Expanded(
                  child: DragToMoveArea(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 12),
                        child: Text(
                          context.l10n.navigationFeed,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                    ),
                  ),
                ),
                if (onShowAll case final showAll?) ...[
                  IconButton(
                    tooltip: context.l10n.desktopSettingsAllDynamics,
                    onPressed: showAll,
                    icon: const Icon(Icons.format_list_bulleted, size: 20),
                  ),
                  const SizedBox(width: 4),
                ],
                SizedBox(
                  width: 32,
                  height: 32,
                  child: IconButton(
                    tooltip: context.l10n.feedCreatePost,
                    padding: EdgeInsets.zero,
                    onPressed: onCreate,
                    icon: const Icon(Icons.add, size: 22),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: searchWidth,
                  child: DesktopSearchBar(
                    controller: searchController,
                    focusNode: searchFocus,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
