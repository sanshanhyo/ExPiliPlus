part of 'update_page.dart';

/// Render a small, inert Markdown subset. A release body is remote content;
/// it never runs HTML, fetches embedded assets, or dispatches app links.
class _UpdateNotes extends StatelessWidget {
  const _UpdateNotes({required this.release, required this.tint});
  final YuriRelease release;
  final Color tint;

  static final _heading = RegExp(r'^#{1,6}\s+(.+)$');
  static final _list = RegExp(r'^(?:[-*+]\s+|\d+[.)]\s+|>\s*)(.*)$');
  static final _inline = RegExp(
    r'\*\*([^*\n]+)\*\*|`([^`\n]+)`|!?\[([^\]\n]+)\]\((https://[^)\s]+)\)',
  );

  Widget _paragraph(BuildContext context, String line) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(
      fontSize: 15,
      height: 1.6,
      color: theme.colorScheme.onSurfaceVariant,
    );
    final spans = <InlineSpan>[];
    var start = 0;
    for (final match in _inline.allMatches(line)) {
      if (match.start > start) {
        spans.add(TextSpan(text: line.substring(start, match.start)));
      }
      final target = Uri.tryParse(match[4] ?? '');
      if (target != null &&
          target.scheme == 'https' &&
          target.host.isNotEmpty &&
          target.userInfo.isEmpty) {
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Tooltip(
              message: target.toString(),
              child: InkWell(
                onTap: () =>
                    launchUrl(target, mode: LaunchMode.externalApplication),
                child: Text(
                  match[3]!,
                  style: style?.copyWith(color: theme.colorScheme.primary),
                ),
              ),
            ),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: match[1] ?? match[2] ?? match[0],
            style: match[2] == null
                ? const TextStyle(fontWeight: FontWeight.w700)
                : TextStyle(
                    fontFamily: 'monospace',
                    backgroundColor: theme.colorScheme.surfaceContainerHigh,
                  ),
          ),
        );
      }
      start = match.end;
    }
    if (start < line.length) spans.add(TextSpan(text: line.substring(start)));
    return Text.rich(TextSpan(children: spans), style: style);
  }

  Widget _section(BuildContext context, String title, IconData icon) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final accent = Color.alphaBlend(
      tint.withValues(alpha: .15),
      colors.surface,
    );
    return Row(
      spacing: 12,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: accent,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(
              icon,
              size: 21,
              color: Color.lerp(
                tint,
                dark ? Colors.white : Colors.black,
                dark ? .45 : .28,
              ),
            ),
          ),
        ),
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final lines = release.changelog.trim().split('\n');
    final items = <Widget>[];
    if (release.isPreview && release.changelog.trim().isEmpty) {
      items.addAll([
        _section(
          context,
          l10n.updateLayoutPreview,
          Icons.dashboard_customize_outlined,
        ),
        const SizedBox(height: 10),
        _paragraph(context, l10n.updateLayoutPreviewBody),
        const SizedBox(height: 28),
        _section(context, l10n.updateLuaPreview, Icons.code_rounded),
        const SizedBox(height: 10),
        _paragraph(context, l10n.updateLuaPreviewBody),
      ]);
    } else {
      if (!_heading.hasMatch(lines.first)) {
        items.add(_section(context, l10n.updateNotes, Icons.notes_rounded));
      }
      if (release.changelog.trim().isEmpty) {
        items
          ..add(const SizedBox(height: 10))
          ..add(_paragraph(context, l10n.updateNoNotes));
      }
      for (final raw in lines) {
        final text = raw.trim();
        if (text.isEmpty) continue;
        final heading = _heading.firstMatch(text);
        final entry = _list.firstMatch(text);
        if (heading != null) {
          if (items.isNotEmpty) items.add(const SizedBox(height: 24));
          items.add(_section(context, heading[1]!, Icons.notes_rounded));
        } else if (text == '---' || text == '***') {
          items.add(const Divider(height: 24));
        } else if (entry != null) {
          items.add(
            Padding(
              padding: const EdgeInsets.only(top: 9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 10, 10, 0),
                    child: Icon(
                      Icons.circle,
                      size: 5,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  Expanded(child: _paragraph(context, entry[1]!)),
                ],
              ),
            ),
          );
        } else {
          items.add(
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: _paragraph(context, text),
            ),
          );
        }
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: items,
    );
  }
}
