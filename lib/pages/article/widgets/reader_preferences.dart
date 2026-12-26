import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

enum ReaderPaper {
  system(null),
  white(Colors.white),
  parchment(Color(0xfffff1d5)),
  green(Color(0xffd8e8d3)),
  black(Colors.black);

  const ReaderPaper(this.color);
  final Color? color;
}

class ReaderPreferences {
  static const cacheKey = 'reader.options.v1';
  ReaderPreferences.from(Object? data) {
    final map = data is Map ? data : const {};
    double value(String key, double initial, double min, double max) {
      final raw = map[key];
      return raw is num && raw.isFinite
          ? raw.toDouble().clamp(min, max)
          : initial;
    }

    size = value('size', 17, 13, 27);
    line = value('line', 1.75, 1.2, 2.4);
    gap = value('gap', 12, 0, 32);
    margin = value('margin', 20, 10, 38);
    paper = ReaderPaper.values[value('paper', 0, 0, 4).round()];
    font = value('font', 0, 0, 2).round();
    justify = map['justify'] == true;
    remember = map['remember'] != false;
  }
  ReaderPreferences.load() : this.from(GStorage.localCache.get(cacheKey));

  late double size, line, gap, margin;
  late ReaderPaper paper;
  late int font;
  late bool justify, remember;
  String? get family => switch (font) {
    1 => 'sans-serif',
    2 => 'serif',
    _ => null,
  };
  List<String>? get fallback => switch (font) {
    1 => const ['PingFang SC', 'Helvetica Neue', 'Roboto'],
    2 => const ['Songti SC', 'Times New Roman', 'Noto Serif CJK SC'],
    _ => null,
  };

  Map<String, dynamic> toMap() => {
    'size': size,
    'line': line,
    'gap': gap,
    'margin': margin,
    'paper': paper.index,
    'font': font,
    'justify': justify,
    'remember': remember,
  };

  ThemeData theme(ThemeData base) {
    final bg = paper.color;
    if (bg == null) return base;
    final dark = paper == ReaderPaper.black;
    final colors = ColorScheme.fromSeed(
      seedColor: base.colorScheme.primary,
      brightness: dark ? Brightness.dark : Brightness.light,
      surface: bg,
    );
    return ThemeData(
      colorScheme: colors,
      scaffoldBackgroundColor: bg,
      textTheme: dark == (base.brightness == Brightness.dark)
          ? base.textTheme
          : null,
    );
  }
}

/// A bounded, device-local shelf. This box is erased by reset-all, not by
/// ordinary image-cache cleanup. Never export account-specific history.
class ReaderShelf {
  ReaderShelf() : account = Accounts.history.mid;
  final int account;
  String get _key => 'reader.progress.v1.$account';
  bool get available => !Pref.historyPause && Accounts.history.mid == account;
  Map<String, double> entries() {
    if (!available || !ReaderPreferences.load().remember) return {};
    final raw = GStorage.localCache.get(_key);
    if (raw is! Map) return {};
    return {
      for (final e in raw.entries)
        if (e.key is String && e.value is num)
          e.key as String: (e.value as num).toDouble(),
    };
  }

  Future<void> save(String key, double progress) async {
    if (!available || !ReaderPreferences.load().remember) return;
    final data = entries()..remove(key);
    data[key] = progress.clamp(0.0, 1.0);
    while (data.length > 400) {
      data.remove(data.keys.first);
    }
    await GStorage.localCache.put(_key, data);
  }
}

Future<void> showReaderPreferences(
  BuildContext context,
  ReaderPreferences pref,
  VoidCallback changed,
) async {
  await showGlassSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheet) => StatefulBuilder(
      builder: (context, rebuild) {
        final l = context.l10n;
        final colors = ColorScheme.of(context);
        void update(VoidCallback change) {
          rebuild(change);
          changed();
        }

        Widget slider(
          String label,
          double v,
          double min,
          double max,
          int divisions,
          ValueChanged<double> assign,
        ) => Row(
          children: [
            SizedBox(width: 88, child: Text(label)),
            Expanded(
              child: Slider(
                min: min,
                max: max,
                divisions: divisions,
                value: v,
                onChanged: (val) => update(() => assign(val)),
              ),
            ),
            SizedBox(
              width: 44,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  v == v.round() ? v.round().toString() : v.toStringAsFixed(2),
                ),
              ),
            ),
          ],
        );
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .77,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l.readerStyle,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final tone in ReaderPaper.values)
                        Builder(
                          builder: (context) {
                            final label = [
                              l.commonDefault,
                              l.readerWhite,
                              l.readerPaper,
                              l.readerGreen,
                              l.readerBlack,
                            ][tone.index];
                            final selected = tone == pref.paper;
                            return Semantics(
                              selected: selected,
                              button: true,
                              child: InkWell(
                                onTap: () => update(() => pref.paper = tone),
                                borderRadius: BorderRadius.circular(16),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 40,
                                      height: 40,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: tone.color ?? colors.surface,
                                        border: Border.all(
                                          color: selected
                                              ? colors.primary
                                              : colors.outlineVariant,
                                          width: selected ? 2 : 1,
                                        ),
                                      ),
                                      child: selected
                                          ? Icon(
                                              Icons.check_rounded,
                                              size: 20,
                                              color: tone.color == null
                                                  ? colors.onSurface
                                                  : tone == ReaderPaper.black
                                                  ? Colors.white
                                                  : Colors.black,
                                            )
                                          : null,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      label,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final (index, name) in [
                        l.commonDefault,
                        l.readerSans,
                        l.readerSerif,
                      ].indexed)
                        ChoiceChip(
                          label: Text(name),
                          selected: pref.font == index,
                          onSelected: (_) => update(() => pref.font = index),
                        ),
                    ],
                  ),
                  slider(
                    l.readerFontSize,
                    pref.size,
                    13,
                    27,
                    14,
                    (v) => pref.size = v,
                  ),
                  slider(
                    l.readerLineHeight,
                    pref.line,
                    1.2,
                    2.4,
                    24,
                    (v) => pref.line = v,
                  ),
                  slider(
                    l.readerParagraph,
                    pref.gap,
                    0,
                    32,
                    16,
                    (v) => pref.gap = v,
                  ),
                  slider(
                    l.readerMargin,
                    pref.margin,
                    10,
                    38,
                    14,
                    (v) => pref.margin = v,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.readerJustify),
                    value: pref.justify,
                    onChanged: (v) => update(() => pref.justify = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.readerRemember),
                    value: pref.remember,
                    onChanged: (v) => update(() => pref.remember = v),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
