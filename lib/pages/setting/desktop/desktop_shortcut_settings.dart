import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion_surface.dart';
import 'package:ex_piliplus/utils/desktop_shortcuts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const _general = [
  DesktopShortcut.focusSearch,
  DesktopShortcut.refresh,
  DesktopShortcut.backToTop,
  DesktopShortcut.help,
  DesktopShortcut.escape,
];

List<DesktopShortcutSettingsEntry> desktopShortcutSettingsEntries(
  BuildContext context,
) => [
  for (final action in [..._general, ...DesktopShortcut.playback])
    DesktopShortcutSettingsEntry(
      action: action,
      title: _actionTitle(context, action),
      group: _general.contains(action)
          ? context.l10n.settingsGeneralTitle
          : context.l10n.settingsPlayerTitle,
      searchAliases: switch (action) {
        .pictureInPicture => context.l10n.desktopShortcutPipAliases.split('|'),
        .wideMode => context.l10n.desktopShortcutWideModeAliases.split('|'),
        .focusSearch => context.l10n.desktopShortcutSearchAliases.split('|'),
        _ => const [],
      },
    ),
];

Future<void> restoreAllDesktopShortcuts() =>
    DesktopShortcutBindings.restoreAll();

class DesktopShortcutSettingsEntry {
  const DesktopShortcutSettingsEntry({
    required this.action,
    required this.title,
    required this.group,
    required this.searchAliases,
  });

  final DesktopShortcut action;
  final String title;
  final String group;
  final List<String> searchAliases;

  String get id => 'shortcut.${action.name}';
  bool get isEditable => action.canRebind;
  List<String> get aliases => [
    action.label(),
    action.label(useDefault: true),
    ...searchAliases,
  ];

  bool isModified() => DesktopShortcutBindings.overrides.containsKey(action);

  Future<void> restoreFrom(BuildContext context) async {
    final conflicts = DesktopShortcutBindings.resetConflicts(action);
    if (conflicts.isNotEmpty) {
      final names = conflicts.map((e) => _actionTitle(context, e)).join(' / ');
      final confirmed = await showGlassDialog<bool>(
        context: context,
        animationStyle: desktopPopupAnimationStyle(context),
        builder: (context) => AlertDialog(
          title: Text(context.l10n.desktopShortcutRestoreTitle),
          content: Text(context.l10n.desktopShortcutRestoreConflict(names)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.l10n.commonCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.l10n.commonConfirm),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
    }
    await DesktopShortcutBindings.restoreDefault(
      action,
      confirmedConflicts: conflicts,
    );
  }

  Widget builder(BuildContext context) => _ShortcutBindingButton(entry: this);
}

class _ShortcutBindingButton extends StatelessWidget {
  const _ShortcutBindingButton({required this.entry});

  final DesktopShortcutSettingsEntry entry;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: DesktopShortcutBindings.revision,
    builder: (context, _, _) {
      final label = entry.action.label();
      if (!entry.isEditable) {
        return Text(label, style: Theme.of(context).textTheme.labelMedium);
      }
      return OutlinedButton(
        key: ValueKey('desktop-shortcut-edit-${entry.action.name}'),
        onPressed: () => _record(context),
        child: Text(label, textAlign: TextAlign.center),
      );
    },
  );

  Future<void> _record(BuildContext context) async {
    if (DesktopShortcutBindings.isRecording) return;
    DesktopShortcutBindings.setRecording(true);
    try {
      await showGlassDialog<void>(
        context: context,
        animationStyle: desktopPopupAnimationStyle(context),
        builder: (context) => _ShortcutRecorder(entry: entry),
      );
    } finally {
      DesktopShortcutBindings.setRecording(false);
    }
  }
}

class _ShortcutRecorder extends StatefulWidget {
  const _ShortcutRecorder({required this.entry});

  final DesktopShortcutSettingsEntry entry;

  @override
  State<_ShortcutRecorder> createState() => _ShortcutRecorderState();
}

class _ShortcutRecorderState extends State<_ShortcutRecorder> {
  DesktopShortcutChord? _candidate;
  DesktopShortcutProblem? _problem;
  bool _saving = false;
  bool _saveFailed = false;

  KeyEventResult _capture(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || event.synthesized) return .ignored;
    if (event.logicalKey == .tab) return .ignored;
    if (DesktopShortcut.escape.matches(event)) {
      if (!_saving) Navigator.pop(context);
      return .handled;
    }
    if (_saving) return .handled;
    if (DesktopShortcutChord.isModifierKey(event.logicalKey)) return .ignored;
    final candidate = DesktopShortcutChord.fromEvent(event);
    setState(() {
      _candidate = candidate;
      _problem = DesktopShortcutBindings.check(widget.entry.action, candidate);
      _saveFailed = false;
    });
    return .handled;
  }

  Future<void> _save() async {
    final candidate = _candidate;
    if (candidate == null || _problem != null || _saving) return;
    setState(() => _saving = true);
    try {
      await DesktopShortcutBindings.assign(widget.entry.action, candidate);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _problem = DesktopShortcutBindings.check(
          widget.entry.action,
          candidate,
        );
        _saveFailed = _problem == null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final String? error;
    if (_problem case final problem?) {
      if (problem.owner case final owner?) {
        final name = _actionTitle(context, owner);
        error = l10n.desktopShortcutAssigned(name);
      } else {
        error = l10n.desktopShortcutReserved;
      }
    } else {
      error = _saveFailed ? l10n.desktopShortcutSaveFailed : null;
    }
    final theme = Theme.of(context);
    return Focus(
      autofocus: true,
      onKeyEvent: _capture,
      child: AlertDialog(
        scrollable: true,
        title: Text(widget.entry.title),
        content: SizedBox(
          width: 300,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Text(l10n.desktopShortcutPressCombo),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _candidate?.label() ?? widget.entry.action.label(),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ),
              if (error != null)
                Text(error, style: TextStyle(color: theme.colorScheme.error)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: Text(context.l10n.commonCancel),
          ),
          FilledButton(
            onPressed: _candidate == null || _problem != null || _saving
                ? null
                : _save,
            child: Text(context.l10n.commonConfirm),
          ),
        ],
      ),
    );
  }
}

String _actionTitle(BuildContext context, DesktopShortcut action) {
  final l10n = context.l10n;
  return switch (action) {
    .focusSearch => l10n.desktopShortcutFocusSearch,
    .refresh => l10n.commonRefresh,
    .backToTop => l10n.desktopShortcutBackToTop,
    .help => l10n.desktopShortcutHelp,
    .escape => l10n.desktopShortcutEscape,
    .up => l10n.desktopShortcutVolumeUp,
    .down => l10n.desktopShortcutVolumeDown,
    .left => l10n.desktopShortcutSeekBackward,
    .right => l10n.desktopShortcutSeekForward,
    .enter => l10n.desktopShortcutSkipOrDanmaku,
    .playPause => l10n.desktopShortcutPlayPause,
    .mute => l10n.desktopShortcutMute,
    .fullscreen => l10n.playerFullScreen,
    .fullscreenInWindow => l10n.desktopShortcutFullscreenInWindow,
    .wideMode => l10n.desktopShortcutWideMode,
    .danmaku => l10n.desktopShortcutDanmaku,
    .subtitles => l10n.desktopShortcutSubtitles,
    .pictureInPicture => l10n.playerPictureInPicture,
    .slowDown => l10n.desktopShortcutSlowDown,
    .speedUp => l10n.desktopShortcutSpeedUp,
    .previousEpisode => l10n.desktopShortcutPreviousEpisode,
    .nextEpisode => l10n.desktopShortcutNextEpisode,
    .normalSpeed => l10n.desktopShortcutNormalSpeed,
    .doubleSpeed => l10n.desktopShortcutDoubleSpeed,
    .previousFrame => l10n.desktopShortcutPreviousFrame,
    .nextFrame => l10n.desktopShortcutNextFrame,
    .screenshot => l10n.playerScreenshot,
    .lockControls => l10n.desktopShortcutLockControls,
    .like => l10n.desktopShortcutLike,
    .triple => l10n.desktopShortcutTriple,
    .coin => l10n.desktopShortcutCoin,
    .favorite => l10n.desktopShortcutFavorite,
    .watchLater => l10n.mineWatchLater,
    .follow => l10n.desktopShortcutFollow,
  };
}
