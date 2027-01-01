part of 'lua_manager.dart';

const _submissionLimit = 65000;
final _submissionUri = Uri.https(
  'github.com',
  '/sanshanhyo/yuri-plugin/issues/new',
  {'template': 'submit.yml'},
);
final _docsUri = Uri.https('sanshanhyo.github.io', '/yuri-plugin/');
const _docsEnabled = bool.fromEnvironment('YURI_DOCS_ENABLED');
final _markdownFence = RegExp(r'^`{3,}$');

Future<String> _submissionSource(
  BuildContext context,
  PlatformFile file,
) async {
  final l10n = context.l10n;
  if (file.extension?.toLowerCase() != 'lua') {
    throw FormatException(l10n.workshopSubmitInvalid);
  }
  if ((file.lengthSync() ?? 0) > _submissionLimit) {
    throw FormatException(l10n.workshopSubmitSize);
  }
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in file.readAsByteStream()) {
    if (bytes.length + chunk.length > _submissionLimit) {
      throw FormatException(l10n.workshopSubmitSize);
    }
    bytes.add(chunk);
  }
  final String source;
  try {
    source = utf8.decode(bytes.takeBytes());
  } on FormatException {
    throw FormatException(l10n.workshopSubmitInvalid);
  }
  if (source.trim().isEmpty ||
      source.contains('\x00') ||
      const LineSplitter()
          .convert(source)
          .any(
            (line) => _markdownFence.hasMatch(line.trim()),
          )) {
    throw FormatException(l10n.workshopSubmitInvalid);
  }
  return source;
}

class _WorkshopTabs extends StatelessWidget {
  const _WorkshopTabs({
    required this.workshop,
    required this.onUpload,
    required this.onSelect,
  });

  final bool workshop;
  final VoidCallback? onUpload;
  final ValueChanged<bool>? onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final openDocs = _docsEnabled
        ? () => launchUrl(_docsUri, mode: LaunchMode.externalApplication)
        : null;
    return LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final wide = box.maxWidth >= 484 * scale.clamp(1.0, 3.0);
        final compact = workshop && box.maxWidth < 330 * scale;
        return Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  spacing: 6,
                  children: [
                    for (final tab in [false, true])
                      ChoiceChip(
                        key: ValueKey(tab ? 'lua-workshop' : 'lua-installed'),
                        selected: tab == workshop,
                        showCheckmark: false,
                        label: Text(tab ? '创意工坊' : '已安装'),
                        avatar: compact
                            ? null
                            : Icon(
                                tab
                                    ? Icons.storefront_outlined
                                    : Icons.extension_outlined,
                                size: 18,
                              ),
                        onSelected: onSelect == null
                            ? null
                            : (_) => onSelect!(tab),
                      ),
                  ],
                ),
              ),
            ),
            if (workshop) ...[
              if (wide)
                TextButton.icon(
                  key: const ValueKey('workshop-upload'),
                  icon: const Icon(Icons.upload_rounded, size: 19),
                  label: Text(l10n.workshopUpload),
                  onPressed: onUpload,
                )
              else
                IconButton(
                  key: const ValueKey('workshop-upload'),
                  icon: const Icon(Icons.upload_rounded, size: 21),
                  tooltip: l10n.workshopUpload,
                  onPressed: onUpload,
                ),
              Tooltip(
                message: _docsEnabled
                    ? 'Yuri Docs'
                    : l10n.workshopDocsUnavailable,
                child: wide
                    ? TextButton.icon(
                        key: const ValueKey('workshop-docs'),
                        iconAlignment: IconAlignment.end,
                        label: const Text('Yuri Docs'),
                        icon: const Icon(Icons.open_in_new, size: 16),
                        onPressed: openDocs,
                      )
                    : IconButton(
                        key: const ValueKey('workshop-docs'),
                        icon: const Icon(
                          Icons.menu_book_outlined,
                          size: 20,
                          semanticLabel: 'Yuri Docs',
                        ),
                        onPressed: openDocs,
                      ),
              ),
            ],
          ],
        );
      },
    );
  }
}
