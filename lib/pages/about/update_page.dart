import 'dart:async';

import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart' show Get, GetNavigation;
import 'package:material_ui/material_ui.dart';
import 'package:yuri/common/assets.dart';
import 'package:yuri/common/widgets/floating_notice.dart';
import 'package:yuri/common/widgets/glass_motion.dart';
import 'package:yuri/common/widgets/glass_routes.dart';
import 'package:yuri/plugin/pl_player/controller.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/release_service.dart';

part 'update_notes.dart';

final _notice = NoticeChannel();
bool _showingPage = false;

String _heading(YuriRelease release) => [
  release.version,
  if (release.codename.isNotEmpty) release.codename,
].join(' ');

Future<void> showUpdateNotice(YuriRelease release) async {
  final overlay = Get.key.currentState?.overlay;
  if (overlay == null || !overlay.mounted) return;
  // A launch check can finish after the user has already entered fullscreen.
  while (overlay.mounted) {
    final player = PlPlayerController.instance;
    if (player == null ||
        (!player.isFullScreen.value && !player.isDesktopPip)) {
      break;
    }
    await Future<void>.delayed(const Duration(seconds: 2));
  }
  if (!overlay.mounted || _showingPage) return;
  final l10n = overlay.context.l10n;
  _notice.show(
    overlay,
    topRight: true,
    duration: const Duration(seconds: 7),
    notice: FloatingNotice(
      icon: Icons.system_update_alt_rounded,
      title: release.isPreview ? l10n.updatePreview : l10n.updateNewVersion,
      message: _heading(release),
      reserveCloseButton: true,
      onTap: () {
        _notice.hide();
        unawaited(openUpdatePage(release));
      },
    ),
  );
}

Future<void> openUpdatePage(YuriRelease release, {bool welcome = false}) async {
  final navigator = Get.key.currentState;
  if (navigator == null || !navigator.mounted || _showingPage) return;
  _notice.hide();
  _showingPage = true;
  try {
    final page = UpdatePage(release: release, welcome: welcome);
    if (PlatformUtils.isDesktop) {
      await showGlassDialog<void>(
        context: navigator.context,
        barrierDismissible: !welcome,
        builder: (_) => Dialog(
          insetPadding: const EdgeInsets.all(20),
          constraints: const BoxConstraints(maxWidth: 946, maxHeight: 626),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: page,
        ),
      );
    } else {
      await navigator.push<void>(MaterialPageRoute<void>(builder: (_) => page));
    }
  } finally {
    _showingPage = false;
  }
}

class UpdatePage extends StatefulWidget {
  const UpdatePage({
    super.key,
    required this.release,
    this.welcome = false,
    this.historyLoader = ReleaseService.history,
    this.detailsLoader = ReleaseService.details,
    this.download = ReleaseService.download,
  });

  final YuriRelease release;
  final bool welcome;
  final Future<List<YuriRelease>> Function() historyLoader;
  final Future<YuriRelease> Function(YuriRelease) detailsLoader;
  final Future<bool> Function(YuriRelease, ReleaseAsset) download;

  @override
  State<UpdatePage> createState() => _UpdatePageState();
}

class _UpdatePageState extends State<UpdatePage> {
  late YuriRelease release = widget.release;
  bool busy = false;
  bool get inArchive => release.version != widget.release.version;
  bool get welcome => widget.welcome && !inArchive;

  Future<void> _history() async {
    if (busy) return;
    final selected = await showGlassDialog<YuriRelease>(
      context: context,
      builder: (_) => _UpdateHistory(
        current: widget.release,
        load: widget.historyLoader,
      ),
    );
    if (!mounted || selected == null) return;
    if (selected.version == widget.release.version) {
      setState(() => release = widget.release);
      return;
    }
    setState(() => busy = true);
    try {
      final details = await widget.detailsLoader(selected);
      if (mounted) setState(() => release = details);
    } catch (_) {
      if (mounted) SmartDialog.showToast(context.l10n.updateUnavailable);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _close() {
    if (inArchive) {
      setState(() => release = widget.release);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _download() async {
    if (busy) return;
    final assets = release.assets;
    final asset = assets.length == 1
        ? assets.single
        : await showGlassDialog<ReleaseAsset>(
            context: context,
            builder: (context) => SimpleDialog(
              title: Text(context.l10n.updateDownload),
              children: [
                for (final option in assets)
                  ListTile(
                    leading: const Icon(Icons.file_download_outlined),
                    title: Text(option.name),
                    subtitle: Text(_size(option.size)),
                    onTap: () => Navigator.of(context).pop(option),
                  ),
              ],
            ),
          );
    if (!mounted || asset == null) return;
    setState(() => busy = true);
    try {
      final success = await widget.download(release, asset);
      if (mounted &&
          success &&
          PlatformUtils.isDesktop &&
          asset.sha256 != null) {
        SmartDialog.showToast(context.l10n.updateSaved);
      }
    } catch (_) {
      if (mounted) SmartDialog.showToast(context.l10n.commonUpdateFailed);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _button(bool wide) {
    final l10n = context.l10n;
    final install =
        !inArchive &&
        !welcome &&
        release.canDownload &&
        !release.isPreview &&
        release.assets.isNotEmpty;
    final label = welcome
        ? l10n.updateWelcome
        : inArchive
        ? l10n.commonBack
        : release.isPreview
        ? l10n.commonDone
        : install
        ? l10n.updateDownload
        : l10n.commonDone;
    return SizedBox(
      width: wide ? 256 : double.infinity,
      height: 50,
      child: FilledButton(
        key: const ValueKey('update-primary'),
        onPressed: busy
            ? null
            : install
            ? _download
            : _close,
        child: busy ? const GlassMotion.dots(size: 28) : Text(label),
      ),
    );
  }

  Widget _hero(bool wide) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = context.l10n;
    final label = release.isPreview
        ? l10n.updatePreview
        : release.channel == 'stable'
        ? l10n.aboutStableBuild
        : l10n.aboutDevelopmentBuild;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(height: wide ? 8 : 16),
        ReleaseMark(release: release, size: wide ? 170 : 152),
        const SizedBox(height: 16),
        Text(
          _heading(release),
          key: const ValueKey('update-heading'),
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -.6,
            height: 1.21,
          ),
        ),
        const SizedBox(height: 12),
        DefaultTextStyle(
          style: theme.textTheme.bodyMedium!.copyWith(
            color: colors.onSurfaceVariant,
          ),
          child: Wrap(
            spacing: 14,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (release.isPreview)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.secondaryContainer,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    child: Text(
                      label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.onSecondaryContainer,
                      ),
                    ),
                  ),
                )
              else
                Text(label),
              if (release.publishedAt case final date?) Text(_date(date)),
              if (release.size case final size? when size > 0 && !inArchive)
                Text(_size(size)),
            ],
          ),
        ),
        const SizedBox(height: 30),
        if (wide) _button(true),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = context.l10n;
    final tint = _tint(release, colors);
    return PopScope<void>(
      canPop: !inArchive,
      onPopInvokedWithResult: (popped, result) {
        if (!popped && inArchive) _close();
      },
      child: Scaffold(
        backgroundColor: colors.surface,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final wide =
                  box.maxWidth >= 720 &&
                  box.maxHeight > 380 &&
                  MediaQuery.textScalerOf(context).scale(14) < 20;
              final notes = _UpdateNotes(release: release, tint: tint);
              return DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: wide
                        ? const Alignment(-.53, -.23)
                        : const Alignment(0, -.65),
                    radius: .82,
                    colors: [
                      tint.withValues(alpha: .105),
                      tint.withValues(alpha: 0),
                    ],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          if (!wide || inArchive) BackButton(onPressed: _close),
                          if (wide)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(left: 10),
                                child: Text(
                                  inArchive
                                      ? l10n.updateHistory
                                      : l10n.updatePageTitle,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            )
                          else
                            const Spacer(),
                          IconButton(
                            tooltip: l10n.updateHistory,
                            onPressed: busy ? null : _history,
                            icon: const Icon(Icons.history_rounded),
                          ),
                          if (wide && !inArchive)
                            CloseButton(onPressed: _close),
                        ],
                      ),
                    ),
                    if (wide) Divider(height: 1, color: colors.outlineVariant),
                    Expanded(
                      child: KeyedSubtree(
                        key: ValueKey(release.version),
                        child: wide
                            ? Row(
                                children: [
                                  Expanded(
                                    flex: 9,
                                    child: SingleChildScrollView(
                                      primary: false,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 24,
                                        vertical: 26,
                                      ),
                                      child: _hero(true),
                                    ),
                                  ),
                                  VerticalDivider(
                                    width: 1,
                                    indent: 32,
                                    endIndent: 32,
                                    color: colors.outlineVariant,
                                  ),
                                  Expanded(
                                    flex: 11,
                                    child: Align(
                                      alignment: Alignment.topCenter,
                                      child: SingleChildScrollView(
                                        key: const ValueKey(
                                          'update-notes-scroll',
                                        ),
                                        primary: false,
                                        padding: const EdgeInsets.fromLTRB(
                                          32,
                                          34,
                                          32,
                                          32,
                                        ),
                                        child: notes,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : SingleChildScrollView(
                                key: const ValueKey('update-notes-scroll'),
                                primary: false,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                ),
                                child: Center(
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 530,
                                    ),
                                    child: Column(
                                      children: [
                                        _hero(false),
                                        Divider(
                                          height: 1,
                                          color: colors.outlineVariant,
                                        ),
                                        const SizedBox(height: 26),
                                        notes,
                                        const SizedBox(height: 26),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ),
                    if (!wide)
                      Center(
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 578),
                          padding: const EdgeInsets.fromLTRB(24, 10, 24, 16),
                          child: _button(false),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

String _size(int bytes) => '${(bytes / 1000000).toStringAsFixed(1)} MB';
String _date(DateTime time) =>
    time.toLocal().toIso8601String().split('T').first;

Color _tint(YuriRelease release, ColorScheme colors) {
  final value = colors.brightness == Brightness.dark
      ? release.themeColorDark ?? release.themeColor
      : release.themeColor;
  return value == null ? colors.primary : Color(value).withValues(alpha: 1);
}

/// Local series art also covers the offline welcome and the legacy archive.
class ReleaseMark extends StatelessWidget {
  const ReleaseMark({super.key, required this.release, required this.size});
  final YuriRelease release;
  final double size;

  // The original P has two inks: silver (#e2e5e9) and cyan (#2dd2e1).
  // Use their red-channel separation to recolor the letter independently.
  static ColorFilter _legacyPalette(Color ink) {
    List<double> channel(double component, double cyan) {
      final slope = (component * 255 - cyan) / (226 - 45);
      return [slope, 0, 0, 0, cyan - 45 * slope];
    }

    // dart format off
    return ColorFilter.matrix([
      ...channel(ink.r, 45),
      ...channel(ink.g, 210),
      ...channel(ink.b, 225),
      0, 0, 0, 1, 0,
    ]);
    // dart format on
  }

  // Blue minus green isolates the violet hair and lens highlights. Neutral
  // areas stay neutral, and lifting the darks keeps the silhouette visible.
  static ColorFilter _yuriPalette(Color tone, bool dark) {
    final lift = dark ? .12 : 0.0;
    final r = (tone.r - .5) * .38;
    final g = (tone.g - .5) * .38;
    final b = (tone.b - .5) * .38;
    // dart format off
    return ColorFilter.matrix([
      1 - lift, -r, r, 0, lift * 255,
      0, 1 - lift - g, g, 0, lift * 255,
      0, -b, 1 - lift + b, 0, lift * 255,
      0, 0, 0, 1, 0,
    ]);
    // dart format on
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tone = _tint(release, colors);
    final dark = colors.brightness == Brightness.dark;
    final series = release.version.split('.').take(2).join('.');
    Widget numericMark() => Center(
      child: ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) => LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(
              tone,
              dark ? Colors.white : const Color(0xff59c2de),
              .45,
            )!,
            tone,
            Color.lerp(tone, const Color(0xffed66ab), .78)!,
          ],
        ).createShader(bounds),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            series,
            style: TextStyle(
              fontSize: size * .81,
              fontWeight: FontWeight.w900,
              letterSpacing: -size * .058,
              height: 1.06,
            ),
          ),
        ),
      ),
    );
    final legacy = release.version.startsWith('1.');
    Widget adapt(Widget image) {
      if (!legacy && series != '2.0') return image;
      final artwork = ColorFiltered(
        colorFilter: legacy
            ? _legacyPalette(Color.lerp(colors.onSurface, tone, .17)!)
            : _yuriPalette(tone, dark),
        child: image,
      );
      // The legacy launcher foreground includes Android's adaptive safe area.
      return Center(
        child: legacy ? Transform.scale(scale: 1.35, child: artwork) : artwork,
      );
    }

    Widget localMark() {
      if (!legacy && series != '2.0') return numericMark();
      return Image.asset(
        legacy ? Assets.exPiliPlusMark : Assets.gamemodeOneMark,
        width: size,
        height: size,
        fit: BoxFit.contain,
        cacheWidth: 512,
        errorBuilder: (_, _, _) => numericMark(),
      );
    }

    return ExcludeSemantics(
      child: SizedBox(
        width: size * 1.31,
        height: size,
        child: adapt(
          release.iconBytes == null
              ? localMark()
              : Image.memory(
                  release.iconBytes!,
                  width: size,
                  height: size,
                  fit: BoxFit.contain,
                  cacheWidth: 512,
                  errorBuilder: (_, _, _) => localMark(),
                ),
        ),
      ),
    );
  }
}

class _UpdateHistory extends StatefulWidget {
  const _UpdateHistory({required this.current, required this.load});
  final YuriRelease current;
  final Future<List<YuriRelease>> Function() load;
  @override
  State<_UpdateHistory> createState() => _UpdateHistoryState();
}

class _UpdateHistoryState extends State<_UpdateHistory> {
  late Future<List<YuriRelease>> _items = widget.load();
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      constraints: const BoxConstraints(maxWidth: 440),
      title: Text(l10n.updateHistory),
      content: SizedBox(
        width: 390,
        child: FutureBuilder<List<YuriRelease>>(
          future: _items,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return TextButton(
                onPressed: () => setState(() => _items = widget.load()),
                child: Text(l10n.commonTapToRetry),
              );
            }
            if (!snapshot.hasData) {
              return const Center(heightFactor: 2, child: GlassMotion.dots());
            }
            final releases = {widget.current.version: widget.current};
            for (final item in snapshot.requireData) {
              releases.putIfAbsent(item.version, () => item);
            }
            return ListView(
              shrinkWrap: true,
              children: [
                for (final item in releases.values)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: ReleaseMark(release: item, size: 36),
                    title: Text(_heading(item)),
                    subtitle: item.publishedAt == null
                        ? null
                        : Text(_date(item.publishedAt!)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).pop(item),
                  ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonClose),
        ),
      ],
    );
  }
}
