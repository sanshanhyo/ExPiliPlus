import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:ex_piliplus/common/widgets/custom_icon.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion_surface.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/pages/setting/slide_color_picker.dart';
import 'package:ex_piliplus/pages/video/controller.dart';
import 'package:ex_piliplus/pages/video/send_danmaku/submission.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class DesktopDanmakuBar extends StatefulWidget {
  const DesktopDanmakuBar({
    super.key,
    required this.controller,
    required this.onOpenSettings,
    this.overlay = false,
  });

  final VideoDetailController controller;
  final VoidCallback onOpenSettings;
  final bool overlay;

  @override
  State<DesktopDanmakuBar> createState() => DesktopDanmakuBarState();
}

class DesktopDanmakuBarState extends State<DesktopDanmakuBar> {
  static const VideoDanmakuStyle _defaultStyle = (
    mode: 1,
    fontSize: 25,
    color: Colors.white,
  );

  final _focusNode = FocusNode(debugLabel: 'desktop danmaku input');
  final _stylePanelHold = Object();
  late final _editor = TextEditingController(
    text: _controller.savedDanmaku.value,
  );
  late final StreamSubscription<String?> _draftListener;

  VideoDetailController get _controller => widget.controller;
  VideoDanmakuStyle get _style => _controller.dmConfig ?? _defaultStyle;

  @override
  void initState() {
    super.initState();
    _draftListener = _controller.savedDanmaku.listen((value) {
      final text = value ?? '';
      if (_editor.text == text) return;
      _editor.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    });
  }

  bool focusInput() {
    if (!mounted || !_focusNode.canRequestFocus) return false;
    _focusNode.requestFocus();
    return true;
  }

  @override
  void dispose() {
    if (widget.overlay) {
      _controller.plPlayerController.holdDesktopControls(
        _stylePanelHold,
        false,
      );
    }
    unawaited(_draftListener.cancel());
    _editor.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final message = _editor.text;
    final controller = _controller;
    if (message.trim().isEmpty || controller.desktopDanmakuSending.value) {
      return;
    }
    final l10n = context.l10n;
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast(l10n.accountPleaseSignIn);
      return;
    }
    final cid = controller.cid.value;
    final bvid = controller.bvid;
    if (cid <= 0 || bvid.isEmpty || !controller.hasCurrentPlaybackSource) {
      return;
    }
    final player = controller.plPlayerController;
    if (player.dmState.contains(cid)) {
      SmartDialog.showToast(l10n.playerUploaderDisabledDanmaku);
      return;
    }
    final account = Accounts.main.mid;
    controller.desktopDanmakuSending.value = true;
    try {
      final result = await postVideoDanmaku(
        cid: cid,
        bvid: bvid,
        progress: player.positionInMilliseconds,
        message: message,
        style: _style,
        midHash: player.midHash,
      );
      if (controller.isClosed || Accounts.main.mid != account) return;
      if (result case Success(:final response)) {
        if (controller.cid.value == cid &&
            controller.bvid == bvid &&
            controller.hasCurrentPlaybackSource) {
          if (controller.savedDanmaku.value == message) {
            controller.savedDanmaku.value = null;
          }
          player.danmakuController?.addDanmaku(response);
        }
        SmartDialog.showToast(l10n.commonSent);
      } else {
        unawaited(result.toast());
      }
    } catch (_) {
      if (!controller.isClosed) {
        SmartDialog.showToast(l10n.networkConnectionError);
      }
    } finally {
      if (!controller.isClosed) controller.desktopDanmakuSending.value = false;
    }
  }

  Future<void> _showStylePanel(BuildContext anchorContext) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final overlay = navigator.overlay?.context.findRenderObject();
    final anchor = anchorContext.findRenderObject();
    if (overlay is! RenderBox || anchor is! RenderBox || !anchor.hasSize) {
      return;
    }
    final bounds =
        anchor.localToGlobal(Offset.zero, ancestor: overlay) & anchor.size;
    final player = _controller.plPlayerController;
    final holdControls = widget.overlay;
    if (holdControls) player.holdDesktopControls(_stylePanelHold, true);
    _focusNode.unfocus();
    try {
      await showGlassDialog<void>(
        context: context,
        animationStyle: desktopPopupAnimationStyle(context),
        useSafeArea: false,
        barrierColor: Colors.transparent,
        builder: (context) => CustomSingleChildLayout(
          delegate: _StylePanelLayout(
            anchor: bounds,
            margin: MediaQuery.viewPaddingOf(context) + const EdgeInsets.all(8),
          ),
          child: StatefulBuilder(
            builder: (context, refresh) => _DesktopDanmakuStylePanel(
              style: _style,
              allowColorful: Accounts.isMainVip,
              onChanged: (value) {
                if (!mounted) return;
                _controller.dmConfig = value;
                refresh(() {});
              },
            ),
          ),
        ),
      );
    } finally {
      if (holdControls) player.holdDesktopControls(_stylePanelHold, false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final player = _controller.plPlayerController;
    final accent = widget.overlay && colors.brightness == Brightness.light
        ? colors.inversePrimary
        : colors.primary;
    return Material(
      type: MaterialType.transparency,
      child: SizedBox(
        height: 40,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          child: Row(
            spacing: 5,
            children: [
              Obx(() {
                final enabled = player.enableShowDanmakuAdaptive.value;
                return IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: enabled
                      ? l10n.playerTurnOffDanmaku
                      : l10n.playerTurnOnDanmaku,
                  iconSize: 20,
                  color: enabled
                      ? accent
                      : widget.overlay
                      ? Colors.white70
                      : colors.onSurfaceVariant,
                  icon: Icon(enabled ? CustomIcons.dm_on : CustomIcons.dm_off),
                  onPressed: () {
                    player.enableShowDanmakuAdaptive.value = !enabled;
                    if (!player.tempPlayerConf) {
                      unawaited(
                        GStorage.setting.put(
                          SettingBoxKey.enableShowDanmaku,
                          !enabled,
                        ),
                      );
                    }
                  },
                );
              }),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: l10n.playerDanmakuSettings,
                color: widget.overlay ? Colors.white : null,
                iconSize: 17,
                icon: const Icon(Icons.tune_rounded),
                onPressed: widget.onOpenSettings,
              ),
              Builder(
                builder: (anchorContext) => IconButton(
                  tooltip: l10n.playerDanmakuStyle,
                  color: widget.overlay ? Colors.white : null,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.text_format_rounded, size: 20),
                  onPressed: () => unawaited(_showStylePanel(anchorContext)),
                ),
              ),
              Expanded(
                child: TextField(
                  controller: _editor,
                  focusNode: _focusNode,
                  onChanged: (value) => _controller.savedDanmaku.value = value,
                  onSubmitted: (_) => _submit(),
                  inputFormatters: [LengthLimitingTextInputFormatter(100)],
                  textInputAction: TextInputAction.send,
                  style: widget.overlay
                      ? theme.textTheme.bodySmall?.copyWith(color: Colors.white)
                      : theme.textTheme.bodySmall,
                  cursorColor: widget.overlay ? accent : null,
                  textAlignVertical: TextAlignVertical.center,
                  decoration: InputDecoration(
                    hintText: l10n.playerDanmakuInputHint,
                    hintStyle: widget.overlay
                        ? const TextStyle(color: Colors.white70)
                        : null,
                    isDense: true,
                    filled: true,
                    fillColor: WidgetStateColor.resolveWith(
                      (states) => states.contains(WidgetState.focused)
                          ? (widget.overlay
                                ? Colors.black.withValues(alpha: .34)
                                : colors.primary.withValues(alpha: .11))
                          : widget.overlay
                          ? Colors.transparent
                          : colors.onSurface.withValues(alpha: .05),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                    border: InputBorder.none,
                    enabledBorder: const OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(18)),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide(
                        color: accent.withValues(alpha: .5),
                      ),
                    ),
                    disabledBorder: InputBorder.none,
                  ),
                ),
              ),
              Obx(() {
                final sending = _controller.desktopDanmakuSending.value;
                final hasText =
                    _controller.savedDanmaku.value?.trim().isNotEmpty ?? false;
                return IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: l10n.commonSend,
                  iconSize: 17,
                  color: accent,
                  disabledColor: widget.overlay ? Colors.white38 : null,
                  onPressed: sending || !hasText ? null : _submit,
                  icon: sending
                      ? const SizedBox.square(
                          dimension: 13,
                          child: GlassMotion.ring(),
                        )
                      : const Icon(Icons.send_rounded),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}

class _StylePanelLayout extends SingleChildLayoutDelegate {
  const _StylePanelLayout({required this.anchor, required this.margin});

  final Rect anchor;
  final EdgeInsets margin;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final available = constraints.deflate(margin);
    final width = math.min(330.0, available.maxWidth);
    return BoxConstraints(
      minWidth: width,
      maxWidth: width,
      maxHeight: available.maxHeight,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    const gap = 6.0;
    final right = math.max(
      margin.left,
      size.width - margin.right - childSize.width,
    );
    final bottom = math.max(
      margin.top,
      size.height - margin.bottom - childSize.height,
    );
    final below = anchor.bottom + gap;
    final above = anchor.top - gap - childSize.height;
    final top = below <= bottom || above < margin.top ? below : above;
    return Offset(
      math.max(margin.left, math.min(anchor.left, right)),
      math.max(margin.top, math.min(top, bottom)),
    );
  }

  @override
  bool shouldRelayout(_StylePanelLayout oldDelegate) =>
      anchor != oldDelegate.anchor || margin != oldDelegate.margin;
}

class _DesktopDanmakuStylePanel extends StatelessWidget {
  const _DesktopDanmakuStylePanel({
    required this.style,
    required this.allowColorful,
    required this.onChanged,
  });

  static const _palette = [
    Colors.white,
    Color(0xFFFE0302),
    Color(0xFFFFD302),
    Color(0xFF89D5FF),
  ];

  final VideoDanmakuStyle style;
  final bool allowColorful;
  final ValueChanged<VideoDanmakuStyle> onChanged;

  Future<void> _openColorPicker(BuildContext context) async {
    await showGlassDialog<void>(
      context: context,
      animationStyle: desktopPopupAnimationStyle(context),
      builder: (context) => AlertDialog(
        clipBehavior: Clip.antiAlias,
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        title: Text(context.l10n.commonColorPicker),
        content: SizedBox(
          width: 280,
          child: SlideColorPicker(
            color: style.color == Colors.transparent
                ? Colors.white
                : style.color,
            onChanged: (color) {
              if (color != null) {
                onChanged((
                  mode: style.mode,
                  fontSize: style.fontSize,
                  color: color,
                ));
              }
            },
          ),
        ),
      ),
    );
  }

  Widget _section(BuildContext context, String label, List<Widget> children) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 90,
          child: Tooltip(
            message: label,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(child: Row(spacing: 4, children: children)),
      ],
    );
  }

  Widget _option(
    BuildContext context,
    String label, {
    required bool selected,
    required VoidCallback onPressed,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Flexible(
      child: Semantics(
        selected: selected,
        child: Tooltip(
          message: label,
          excludeFromSemantics: true,
          child: TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 28),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              foregroundColor: selected
                  ? colors.primary
                  : colors.onSurfaceVariant,
              backgroundColor: selected
                  ? colors.primary.withValues(alpha: 0.12)
                  : null,
              textStyle: Theme.of(context).textTheme.labelMedium,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            onPressed: onPressed,
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
      ),
    );
  }

  Widget _colorOption(
    BuildContext context, {
    required String label,
    required bool selected,
    required Widget icon,
    required VoidCallback onPressed,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      child: IconButton(
        tooltip: label,
        color: selected ? colors.primary : colors.onSurfaceVariant,
        constraints: const BoxConstraints.tightFor(width: 28, height: 28),
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.standard,
        style: ButtonStyle(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          backgroundColor: selected
              ? WidgetStatePropertyAll(colors.primary.withValues(alpha: 0.12))
              : null,
        ),
        onPressed: onPressed,
        icon: icon,
      ),
    );
  }

  void _changeColor(Color color) =>
      onChanged((mode: style.mode, fontSize: style.fontSize, color: color));

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final customColor =
        style.color != Colors.transparent && !_palette.contains(style.color);
    return Material(
      color: colors.surfaceContainerHigh,
      elevation: 5,
      shadowColor: colors.shadow.withValues(alpha: 0.27),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.65)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 3,
          children: [
            _section(context, l10n.playerDanmakuStyle, [
              for (final (mode, label) in [
                (1, l10n.playerDanmakuScrolling),
                (5, l10n.playerDanmakuTop),
                (4, l10n.playerDanmakuBottom),
              ])
                _option(
                  context,
                  label,
                  selected: style.mode == mode,
                  onPressed: () => onChanged((
                    mode: mode,
                    fontSize: style.fontSize,
                    color: style.color,
                  )),
                ),
            ]),
            _section(context, l10n.playerDanmakuFontSize, [
              for (final (fontSize, label) in [
                (18, l10n.commonSmall),
                (25, l10n.commonStandard),
              ])
                _option(
                  context,
                  label,
                  selected: style.fontSize == fontSize,
                  onPressed: () => onChanged((
                    mode: style.mode,
                    fontSize: fontSize,
                    color: style.color,
                  )),
                ),
            ]),
            _section(context, l10n.playerDanmakuColor, [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      for (final color in _palette)
                        _colorOption(
                          context,
                          label:
                              '#${(color.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}',
                          selected: color == style.color,
                          icon: Container(
                            width: 16,
                            height: 16,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: color,
                              border: Border.all(color: colors.outlineVariant),
                            ),
                            child: color == style.color
                                ? Icon(
                                    Icons.check_rounded,
                                    size: 11,
                                    color:
                                        ThemeData.estimateBrightnessForColor(
                                              color,
                                            ) ==
                                            Brightness.light
                                        ? Colors.black
                                        : Colors.white,
                                  )
                                : null,
                          ),
                          onPressed: () => _changeColor(color),
                        ),
                      _colorOption(
                        context,
                        label: l10n.commonColorPicker,
                        selected: customColor,
                        icon: Icon(
                          Icons.colorize_outlined,
                          size: 15,
                          color: customColor ? style.color : null,
                        ),
                        onPressed: () => unawaited(_openColorPicker(context)),
                      ),
                      if (allowColorful)
                        _colorOption(
                          context,
                          label: l10n.playerDanmakuColored,
                          selected: style.color == Colors.transparent,
                          icon: const Icon(
                            Icons.auto_awesome_outlined,
                            size: 15,
                          ),
                          onPressed: () => _changeColor(Colors.transparent),
                        ),
                    ],
                  ),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
