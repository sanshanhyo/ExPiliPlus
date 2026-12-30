import 'package:yuri/common/widgets/glass_routes.dart';

import 'dart:async' show Timer, unawaited;

import 'package:yuri/common/widgets/desktop_motion_surface.dart';
import 'package:yuri/common/widgets/floating_notice.dart';
import 'package:yuri/utils/desktop_shortcuts.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';

enum DesktopShortcutPage {
  home,
  dynamics,
  searchResults,
  prediction,
  settings,
  sidePanel,
  playback,
  livePlayback,
}

bool isDesktopShortcutHelpEvent(KeyEvent event) =>
    DesktopShortcut.help.matches(event) && !isEditingDesktopText;

/// Both the current nested page and its outer route must accept input.
bool isDesktopShortcutRouteCurrent(BuildContext context) {
  if (SmartDialog.checkExist() ||
      !TickerMode.getValuesNotifier(context).value.enabled) {
    return false;
  }
  var route = ModalRoute.of(context);
  while (route != null) {
    if (!route.isCurrent) return false;
    final outerContext = route.navigator?.context;
    if (outerContext == null) break;
    route = ModalRoute.of(outerContext);
  }
  return true;
}

/// Only the visible page gets to handle application-wide desktop shortcuts.
class DesktopShortcutScope extends StatefulWidget {
  const DesktopShortcutScope({
    super.key,
    required this.page,
    required this.child,
    this.isVisible,
    this.hasRecommendationHistory,
    this.onFocusSearch,
    this.onRefresh,
    this.onBackToTop,
  });

  final DesktopShortcutPage page;
  final Widget child;
  final bool Function()? isVisible;
  final bool Function()? hasRecommendationHistory;
  final VoidCallback? onFocusSearch;
  final VoidCallback? onRefresh;
  final VoidCallback? onBackToTop;

  static const _macOSMenuChannel = MethodChannel(
    'io.github.sanshanhyo.expiliplus/desktop_shortcuts',
  );
  static bool _observingNativeBindings = false;

  static void installMacOSMenuHandler() {
    DesktopShortcutChord.trackMacOSModifiers();
    _macOSMenuChannel.setMethodCallHandler((call) async {
      if (call.method == 'refresh') {
        return !DesktopShortcutBindings.isRecording &&
            DesktopShortcut.refresh.chord ==
                DesktopShortcut.refresh.defaultChord &&
            _DesktopShortcutScopeState._dispatchShortcut(.refresh);
      }
      if (call.method != 'focusSearch') throw MissingPluginException();
      // Consume the menu action during composition so AppKit's native Find
      // fallback cannot interrupt the input method.
      return DesktopShortcutBindings.isRecording ||
          isComposingDesktopText ||
          _DesktopShortcutScopeState._dispatchShortcut(.focusSearch);
    });
    if (!_observingNativeBindings) {
      _observingNativeBindings = true;
      DesktopShortcutBindings.revision.addListener(_syncMacOSSearchBinding);
      DesktopShortcutBindings.recording.addListener(_syncMacOSSearchBinding);
    }
    _syncMacOSSearchBinding();
  }

  static void _syncMacOSSearchBinding() => unawaited(() async {
    final chord = DesktopShortcut.focusSearch.chord;
    try {
      await _macOSMenuChannel.invokeMethod<void>('setSearchBinding', {
        'key': chord.macOSKeyEquivalent,
        'modifiers': chord.modifiers,
        'recording': DesktopShortcutBindings.isRecording,
        'defaultRefresh':
            DesktopShortcut.refresh.chord ==
            DesktopShortcut.refresh.defaultChord,
      });
    } on MissingPluginException {
      // The shortcut still works through Flutter on hosts without AppKit.
    }
  }());

  @override
  State<DesktopShortcutScope> createState() => _DesktopShortcutScopeState();
}

class _DesktopShortcutScopeState extends State<DesktopShortcutScope> {
  static final _scopes = <_DesktopShortcutScopeState>[];
  static const _pageShortcuts = [
    DesktopShortcut.focusSearch,
    DesktopShortcut.refresh,
    DesktopShortcut.backToTop,
    DesktopShortcut.help,
  ];

  static bool _dispatch(KeyEvent event) {
    if (event is! KeyDownEvent || DesktopShortcutBindings.isRecording) {
      return false;
    }
    for (final shortcut in _pageShortcuts) {
      if (shortcut.matches(event)) {
        return _dispatchShortcut(shortcut);
      }
    }
    return false;
  }

  static bool _dispatchShortcut(DesktopShortcut shortcut) {
    if (isComposingDesktopText ||
        (isEditingDesktopText &&
            (shortcut != .focusSearch || !shortcut.chord.canUseWhileEditing))) {
      return false;
    }
    for (final scope in _scopes.reversed) {
      if (scope._handleShortcut(shortcut)) return true;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    if (_scopes.isEmpty) HardwareKeyboard.instance.addHandler(_dispatch);
    _scopes.add(this);
  }

  Timer? _refreshTimer;
  OverlayEntry? _refreshNotice;

  void _clearRefreshNotice() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    _refreshNotice?.remove();
    _refreshNotice?.dispose();
    _refreshNotice = null;
  }

  void _showRefreshNotice() {
    final overlay = Navigator.maybeOf(context, rootNavigator: true)?.overlay;
    if (overlay == null) return;
    for (final scope in _scopes) {
      scope._clearRefreshNotice();
    }
    final notice = OverlayEntry(
      builder: (context) => Positioned(
        bottom: MediaQuery.paddingOf(context).bottom + 16,
        right: 16,
        child: IgnorePointer(
          child: SizedBox(
            width: 152,
            child: FloatingNotice(
              icon: Icons.refresh_rounded,
              message: '${context.l10n.commonRefresh}…',
            ),
          ),
        ),
      ),
    );
    _refreshNotice = notice;
    overlay.insert(notice);
    _refreshTimer = Timer(
      const Duration(milliseconds: 1050),
      _clearRefreshNotice,
    );
  }

  @override
  void dispose() {
    _clearRefreshNotice();
    _scopes.remove(this);
    if (_scopes.isEmpty) HardwareKeyboard.instance.removeHandler(_dispatch);
    super.dispose();
  }

  bool _handleShortcut(DesktopShortcut shortcut) {
    final action = switch (shortcut) {
      .focusSearch => widget.onFocusSearch,
      .refresh => widget.onRefresh,
      .backToTop => widget.onBackToTop,
      .help => _showHelp,
      _ => null,
    };
    if (action == null ||
        !mounted ||
        widget.isVisible?.call() == false ||
        !isDesktopShortcutRouteCurrent(context)) {
      return false;
    }
    if (shortcut == .refresh) _showRefreshNotice();
    action();
    return true;
  }

  void _showHelp() => unawaited(
    showDesktopShortcutHelp(
      context,
      page: widget.page,
      hasRecommendationHistory:
          widget.hasRecommendationHistory?.call() ?? false,
      canFocusSearch: widget.onFocusSearch != null,
      canRefresh: widget.onRefresh != null,
      canBackToTop: widget.onBackToTop != null,
    ),
  );

  @override
  Widget build(BuildContext context) => widget.child;
}

Future<void> showDesktopShortcutHelp(
  BuildContext context, {
  required DesktopShortcutPage page,
  bool hasRecommendationHistory = false,
  bool canFocusSearch = false,
  bool canRefresh = false,
  bool canBackToTop = false,
  bool? isMacOS,
}) => showGlassDialog<void>(
  context: context,
  animationStyle: desktopPopupAnimationStyle(context),
  builder: (context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context);
    String tr(String simplified, String traditional, String english) =>
        switch ((locale.languageCode, locale.scriptCode)) {
          ('zh', 'Hant') => traditional,
          ('zh', _) => simplified,
          _ => english,
        };
    final theme = Theme.of(context);
    final title = tr('快捷键', '快速鍵', 'Shortcuts');
    String keys(List<DesktopShortcut> shortcuts, {bool useDefault = false}) =>
        shortcuts
            .map(
              (shortcut) =>
                  shortcut.label(isMacOS: isMacOS, useDefault: useDefault),
            )
            .join(' / ');
    final playback = page == .playback || page == .livePlayback;
    final mouseSide = tr('鼠标侧键', '滑鼠側鍵', 'Mouse side buttons');
    final rows = <(String, String)>[
      if (canFocusSearch) ...[
        (
          keys([.focusSearch]),
          page == .settings
              ? l10n.desktopSettingsSearchHint
              : tr('聚焦搜索框', '聚焦搜尋框', 'Focus search'),
        ),
        if (page != .settings) ...[
          (
            keys([.up, .down], useDefault: true),
            tr('选择搜索建议', '選擇搜尋建議', 'Select a search suggestion'),
          ),
          (
            keys([.enter], useDefault: true),
            tr('提交搜索', '提交搜尋', 'Submit search'),
          ),
        ],
      ],
      if (canRefresh) (keys([.refresh]), l10n.commonRefresh),
      if (canBackToTop) (keys([.backToTop]), tr('返回顶部', '回到頂端', 'Back to top')),
      if (playback) ...[
        (keys([.playPause]), tr('播放或暂停', '播放或暫停', 'Play or pause')),
        if (page != .livePlayback)
          (
            keys([.left, .right]),
            tr('快退或快进', '快退或快進', 'Seek backward or forward'),
          ),
        (keys([.up, .down]), tr('调节音量', '調整音量', 'Adjust volume')),
        (keys([.mute]), tr('切换静音', '切換靜音', 'Toggle mute')),
        (keys([.fullscreen]), l10n.playerFullScreen),
        (
          keys([.fullscreenInWindow]),
          tr('窗口内全屏', '視窗內全螢幕', 'Full screen within window'),
        ),
        (keys([.pictureInPicture]), l10n.playerPictureInPicture),
        (keys([.danmaku]), tr('开关弹幕', '切換彈幕', 'Toggle danmaku')),
        (
          keys([.enter]),
          tr('跳过片段或输入弹幕', '略過片段或輸入彈幕', 'Skip segment or enter danmaku'),
        ),
        (keys([.screenshot]), l10n.playerScreenshot),
        (
          keys([.lockControls]),
          tr('全屏时锁定控件', '全螢幕時鎖定控制項', 'Lock controls in full screen'),
        ),
        (
          keys([.normalSpeed, .doubleSpeed]),
          tr('设为 1 或 2 倍速', '設為 1 或 2 倍速', 'Set 1× or 2× speed'),
        ),
        if (page == .playback) ...[
          (keys([.wideMode]), tr('切换宽屏', '切換寬螢幕', 'Toggle wide mode')),
          (keys([.subtitles]), tr('开关字幕', '切換字幕', 'Toggle subtitles')),
          (
            keys([.slowDown, .speedUp]),
            tr('调整倍速', '調整倍速', 'Change playback speed'),
          ),
          (
            keys([.previousEpisode, .nextEpisode]),
            tr('上一集或下一集', '上一集或下一集', 'Previous or next episode'),
          ),
          (
            keys([.previousFrame, .nextFrame]),
            tr('逐帧后退或前进', '逐格後退或前進', 'Step backward or forward one frame'),
          ),
          (
            keys([.like]),
            tr('点赞，长按三连', '按讚，長按三連', 'Like, or hold for triple action'),
          ),
          (keys([.triple]), tr('长按三连', '長按三連', 'Hold for triple action')),
          (keys([.coin]), tr('投币', '投幣', 'Give coins')),
          (keys([.favorite]), tr('快速收藏', '快速收藏', 'Quick favorite')),
          (keys([.watchLater]), l10n.mineWatchLater),
          (keys([.follow]), tr('关注操作', '關注操作', 'Follow options')),
        ] else
          (keys([.like, .triple]), l10n.commonRefresh),
      ],
      if (hasRecommendationHistory) ...[
        (
          mouseSide,
          tr('切换推荐批次', '切換推薦批次', 'Browse recommendation history'),
        ),
        (
          tr('鼠标右键', '滑鼠右鍵', 'Right click'),
          tr('打开视频菜单', '開啟影片選單', 'Open video menu'),
        ),
        (
          tr('鼠标中键', '滑鼠中鍵', 'Middle click'),
          tr('在浏览器中打开视频', '在瀏覽器中開啟影片', 'Open video in browser'),
        ),
      ],
      if (page == .searchResults)
        (
          mouseSide,
          tr('切换搜索结果历史', '切換搜尋結果記錄', 'Browse search results history'),
        ),
      (
        keys([.escape]),
        canFocusSearch && page != .settings
            ? tr('收起搜索浮窗', '收起搜尋浮窗', 'Dismiss search suggestions')
            : tr(
                '关闭当前浮层或返回',
                '關閉目前浮層或返回',
                'Dismiss current overlay or go back',
              ),
      ),
      (keys([.help]), tr('显示快捷键', '顯示快速鍵', 'Show shortcuts')),
    ];
    return AlertDialog(
      title: Text(title),
      scrollable: true,
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: [
            for (final (key, description) in rows)
              Row(
                spacing: 12,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(description, style: theme.textTheme.bodyMedium),
                  ),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(key, style: theme.textTheme.labelMedium),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.commonClose),
        ),
      ],
    );
  },
);
