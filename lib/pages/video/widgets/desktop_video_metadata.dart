import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/id_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

class DesktopVideoMetadata extends StatelessWidget {
  const DesktopVideoMetadata({
    super.key,
    required this.statistics,
    required this.bvid,
    required this.aid,
  });

  final Widget statistics;
  final String bvid;
  final int aid;

  @override
  Widget build(BuildContext context) {
    final identifiers = [
      if (IdUtils.bvRegexExact.hasMatch(bvid)) 'BV${bvid.substring(2)}',
      if (aid > 0) 'av$aid',
    ];
    if (identifiers.isEmpty) return statistics;

    final links = Wrap(
      alignment: WrapAlignment.end,
      spacing: 8,
      children: [for (final id in identifiers) _IdentifierLink(id)],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >=
            MediaQuery.textScalerOf(context).scale(540)) {
          return Row(
            spacing: 12,
            children: [
              Expanded(child: statistics),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * 0.48,
                ),
                child: links,
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 2,
          children: [
            statistics,
            Align(alignment: AlignmentDirectional.centerEnd, child: links),
          ],
        );
      },
    );
  }
}

class _IdentifierLink extends StatelessWidget {
  const _IdentifierLink(this.id);

  final String id;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall ?? const TextStyle(fontSize: 12);
    return TextButton(
      onPressed: () => Utils.copyText(id, needToast: false),
      style:
          TextButton.styleFrom(
            foregroundColor: theme.colorScheme.primary,
            textStyle: style.copyWith(decoration: TextDecoration.none),
            overlayColor: Colors.transparent,
            splashFactory: NoSplash.splashFactory,
            minimumSize: const Size(0, 24),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.standard,
            enabledMouseCursor: SystemMouseCursors.click,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? BorderSide(color: theme.colorScheme.primary)
                  : BorderSide.none,
            ),
          ),
      child: Text(
        id,
        semanticsLabel: '${context.l10n.commonCopy} $id',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
