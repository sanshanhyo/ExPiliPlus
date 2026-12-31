import 'dart:async' show Timer;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:yuri/pages/rcmd/widgets/desktop_feed_layout.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/pages/studio/studio_group_view.dart';
import 'package:yuri/pages/studio/studio_media_geometry.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:yuri/features/home/home_tabs.dart';
import 'package:yuri/models/common/home_tab_type.dart';
import 'package:yuri/pages/main/widgets/mobile_studio_navigation.dart';
import 'package:yuri/utils/grid.dart' show SliverGridDelegateWithExtentAndRatio;
import 'package:yuri/utils/storage.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/l10n/generated/app_localizations.dart';
import 'package:yuri/common/style.dart';
import 'package:yuri/common/widgets/video_card/studio_video_template.dart';

part 'studio_canvas.dart';
part 'studio_profiles_menu.dart';
part 'studio_composition.dart';
part 'studio_mobile.dart';

class StudioButton extends StatelessWidget {
  const StudioButton({super.key});

  static const title = '自定义布局';
  static const icon = Icons.dashboard_customize_outlined;

  static StudioArea? matchMobileSearch(String query) {
    final tokens = query.toLowerCase().split(RegExp(r'\s+'));
    return const {
          StudioArea.home: '自定义布局 首页主页 频道 组合 布局方案 推荐卡片密度 layout home',
          StudioArea.sidebar: '自定义布局 导航栏 底栏 layout navigation',
          StudioArea.card: '自定义布局 视频卡片 layout card',
          StudioArea.player: '自定义布局 播放器 控件 layout player',
        }.entries
        .where((entry) => tokens.every(entry.value.contains))
        .firstOrNull
        ?.key;
  }

  static Future<void> open(
    BuildContext context, {
    StudioArea initialArea = StudioArea.home,
  }) => showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => StudioEditor(
      initialArea: initialArea,
      trending: Pref.enableTrending,
      separateDanmakuBar: Pref.showDesktopDanmakuBar,
    ),
  );

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: title,
    onPressed: () => open(context),
    icon: const Icon(icon, size: 20),
    constraints: const BoxConstraints.tightFor(width: 40, height: 40),
  );
}

const _areas = {
  StudioArea.home: ('首页', Icons.home_outlined, '卡片宽度'),
  StudioArea.sidebar: ('侧边栏', Icons.view_sidebar_outlined, '侧栏宽度'),
  StudioArea.card: ('视频卡片', Icons.view_agenda_outlined, '标题字号'),
  StudioArea.player: ('播放器', Icons.smart_display_outlined, '按钮大小'),
};

const _blocks = {
  'home': ('首页', Icons.home_outlined),
  'mine': ('我的', Icons.person_outline_rounded),
  'dmChart': ('弹幕热度', Icons.insights_rounded),
  'superResolution': ('超分', Icons.hd_outlined),
  'viewPoints': ('看点', Icons.bookmarks_outlined),
  'episode': ('选集', Icons.playlist_play_rounded),
  'fit': ('画面比例', Icons.aspect_ratio),
  'aiTranslate': ('AI 翻译', Icons.translate_rounded),
  'search': ('搜索', Icons.search_rounded),
  'following': ('我的关注', Icons.people_outline),
  'live': ('直播', Icons.live_tv_outlined),
  'ranking': ('排行榜', Icons.leaderboard_outlined),
  'bangumi': ('番剧', Icons.movie_outlined),
  'dynamics': ('动态', Icons.dynamic_feed_outlined),
  'subscription': ('订阅', Icons.subscriptions_outlined),
  'comments': ('评论历史', Icons.chat_bubble_outline),
  'prediction': ('预测中心', Icons.poll_outlined),
  'hot': ('热门', Icons.whatshot_outlined),
  'gap': ('空白', Icons.space_bar_rounded),
  'divider': ('分隔线', Icons.horizontal_rule),
  'header': ('频道栏', Icons.tab_outlined),
  'quick': ('常用入口', Icons.apps_rounded),
  'recent': ('继续观看', Icons.history_rounded),
  'popular': ('热搜', Icons.local_fire_department_outlined),
  'feed': ('内容流', Icons.grid_view_rounded),
  'watchLater': ('稍后再看', Icons.watch_later_outlined),
  'history': ('历史记录', Icons.history_rounded),
  'messages': ('消息', Icons.notifications_none_rounded),
  'favorites': ('收藏', Icons.star_border_rounded),
  'offline': ('离线缓存', Icons.download_outlined),
  'cover': ('封面', Icons.image_outlined),
  'title': ('标题', Icons.title_rounded),
  'author': ('作者', Icons.person_outline_rounded),
  'date': ('发布时间', Icons.schedule_rounded),
  'stats': ('播放量与时长', Icons.bar_chart_rounded),
  'prev': ('上一个', Icons.skip_previous_rounded),
  'play': ('播放', Icons.play_arrow_rounded),
  'next': ('下一个', Icons.skip_next_rounded),
  'volume': ('音量', Icons.volume_up_rounded),
  'time': ('时间', Icons.access_time_rounded),
  'space': ('弹性空白', Icons.space_bar_rounded),
  'danmaku': ('弹幕', Icons.subtitles_outlined),
  'subtitle': ('字幕', Icons.closed_caption_outlined),
  'speed': ('倍速', Icons.speed_rounded),
  'quality': ('画质', Icons.hd_outlined),
  'settings': ('设置', Icons.settings_outlined),
  'wide': ('宽屏', Icons.crop_16_9_rounded),
  'mini': ('小窗', Icons.picture_in_picture_alt_rounded),
  'pip': ('画中画', Icons.picture_in_picture_outlined),
  'fullscreen': ('全屏', Icons.fullscreen_rounded),
};

class StudioEditor extends StatefulWidget {
  const StudioEditor({
    super.key,
    this.initialArea = StudioArea.home,
    this.trending = true,
    this.separateDanmakuBar = true,
  });

  final StudioArea initialArea;
  final bool trending;
  final bool separateDanmakuBar;

  @override
  State<StudioEditor> createState() => _StudioEditorState();
}

typedef _Drag = ({StudioArea area, String id});
typedef _Revision = ({StudioArea area, StudioBook book, bool landscape});

class _StudioEditorState extends State<StudioEditor> {
  late StudioArea area = widget.initialArea;
  StudioBook _base = StudioLayout.book;
  StudioBook _book = StudioLayout.book;
  bool _landscape = StudioLayout.landscape;
  Orientation? _deviceOrientation;
  final _canvasScroll = ScrollController(keepScrollOffset: false);
  final _libraryScroll = ScrollController(keepScrollOffset: false);
  Timer? _edgeTimer;
  bool _dragging = false;
  Offset? _pointer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!StudioLayout.mobile) return;
    final direction = MediaQuery.orientationOf(context);
    // Honor a manually selected target until the device actually rotates.
    if (_deviceOrientation == direction) return;
    _deviceOrientation = direction;
    _stopDrag();
    _landscape = direction == Orientation.landscape;
    _clearSelection();
  }

  Size get _phoneViewport {
    final window = MediaQuery.sizeOf(context);
    return (window.width > window.height) == _landscape
        ? window
        : window.flipped;
  }

  double get _phoneContentWidth {
    final insets = MediaQuery.viewPaddingOf(context);
    final same =
        _deviceOrientation ==
        (_landscape ? Orientation.landscape : Orientation.portrait);
    return math.max(
      1.0,
      _phoneViewport.width -
          (same
              ? insets.horizontal
              : _landscape
              ? insets.vertical
              : 0),
    );
  }

  bool get _verticalRail => _landscape || Pref.useSideBar;
  double get _phoneFeedWidth {
    final railWidth = customNavigation(draft)
        ? (draft.size(.sidebar) ?? StudioArea.sidebar.platformDefaultSize)
              .toDouble()
        : StudioLayout.tablet && Pref.optTabletNav
        ? (Pref.hideSideBarLabel ? 80.0 : 130.0)
        : 72.0;
    return math.max(
      1.0,
      _phoneContentWidth -
          (_verticalRail ? railWidth + 1 : 0) -
          2 * Style.safeSpace,
    );
  }

  bool get _mobileFeed => StudioLayout.mobile && area == StudioArea.home;
  int get _previewColumns =>
      (_mobileFeed ? _dragSize : null) ??
      draft.homeColumns ??
      SliverGridDelegateWithExtentAndRatio.columnsFor(
        _phoneFeedWidth,
        (draft.size(.home) ?? StudioArea.home.defaultSize).toDouble(),
        Style.cardSpace,
      );

  void _stopDrag() {
    _dragging = false;
    _pointer = null;
    _edgeTimer?.cancel();
    _edgeTimer = null;
  }

  void _updateDrag(Offset global) {
    if (!_dragging) return;
    _pointer = global;
    _edgeTimer ??= Timer.periodic(const Duration(milliseconds: 16), (_) {
      final pointer = _pointer;
      if (!mounted || pointer == null) return _stopDrag();
      for (final controller in [_canvasScroll, _libraryScroll]) {
        if (controller.positions.length != 1) continue;
        final position = controller.position;
        final box = position.context.notificationContext?.findRenderObject();
        if (box is! RenderBox ||
            !box.attached ||
            !box.hasSize ||
            !position.hasContentDimensions) {
          continue;
        }
        final local = box.globalToLocal(pointer);
        if (!(Offset.zero & box.size).contains(local)) continue;
        final edge = math.min(48.0, box.size.height / 4);
        final amount = local.dy < edge
            ? local.dy - edge
            : math.max(0.0, local.dy - box.size.height + edge);
        final target = (position.pixels + amount / 4).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        );
        if (target != position.pixels) controller.jumpTo(target);
        break;
      }
    });
  }

  @override
  void dispose() {
    _stopDrag();
    _canvasScroll.dispose();
    _libraryScroll.dispose();
    super.dispose();
  }

  StudioProfiles get _profiles => _book.forDirection(_landscape);
  double _drawerFraction = .43;
  bool _horizontalCard = false;
  bool get _mobileNav => StudioLayout.mobile && area == StudioArea.sidebar;
  bool _locked(String id) =>
      area.requiredItems.contains(id) ||
      (_mobileNav &&
          (id == 'home' || id == 'dynamics') &&
          !items.contains(id == 'home' ? 'dynamics' : 'home') &&
          items.contains(id));
  StudioLayout get draft => _profiles.active;
  bool _previewSeries = !StudioLayout.mobile;
  bool? _previewFullscreen;
  bool _previewExtras = false;
  bool _multi = false;
  final _selected = <String>{};
  int? _dragGap;
  _Drag? _copied;
  final _undo = <_Revision>[];
  final _redo = <_Revision>[];
  bool _saving = false;
  bool _error = false;
  String? _selection;
  int? _dragSize;

  List<String> get items => draft.resolvedItems(area);
  // This modal cannot change script permissions. A dormant slot can still be
  // dragged or removed even if its owner was disabled on another device.
  late final _scripts = {
    for (final a in StudioArea.values) a: a.scriptBlocks,
  };
  (String, IconData) _block(String id) {
    final known = _blocks[StudioLayout.kind(id)];
    if (known != null) return known;
    final name = _scripts[area]?[id];
    return name == null
        ? (StudioLayout.scriptId(id), Icons.extension_off_outlined)
        : (name, Icons.extension_outlined);
  }

  int get size => _dragSize ?? draft.size(area) ?? area.platformDefaultSize;
  ColorScheme get colors => Theme.of(context).colorScheme;

  void _change(StudioLayout next) => _changeProfiles(_profiles.update(next));

  void _changeProfiles(StudioProfiles next) =>
      _changeBook(_book.update(next, _landscape));

  void _changeBook(StudioBook next, {bool? landscape}) {
    if (identical(next, _book) && landscape == null) return;
    setState(() {
      _undo.add((area: area, book: _book, landscape: _landscape));
      if (_undo.length > 100) _undo.removeAt(0);
      _redo.clear();
      if (landscape != null ||
          next.forDirection(_landscape).name != _profiles.name) {
        _clearSelection();
      }
      _landscape = landscape ?? _landscape;
      _book = next;
      _error = false;
    });
  }

  void _step(List<_Revision> from, List<_Revision> to) {
    if (_saving || from.isEmpty) return;
    setState(() {
      final revision = from.removeLast();
      to.add((area: revision.area, book: _book, landscape: _landscape));
      area = revision.area;
      _book = revision.book;
      _landscape = revision.landscape;
      _clearSelection();
    });
  }

  void _redraw(VoidCallback callback) => setState(callback);

  void _selectBlockAfterEdit(String id) => setState(() {
    _clearSelection();
    _selection = id;
  });

  void _clearSelection() {
    _dragSize = null;
    _dragGap = null;
    _selection = null;
    _multi = false;
    _selected.clear();
  }

  void _selectBlock(String id) => setState(() {
    if (_multi) {
      if (!area.requiredItems.contains(id) && !_selected.add(id)) {
        _selected.remove(id);
      }
    } else {
      _selection = id;
    }
  });

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      if (!identical(_base, StudioLayout.book)) {
        setState(() {
          _base = _book = StudioLayout.book;
          _undo.clear();
          _redo.clear();
          _clearSelection();
          _saving = false;
        });
        return;
      }
      await _book.save();
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (StudioLayout.mobile) {
      // Listener remains mounted even when the item that started the drag
      // scrolls off screen and its lazy list element gets disposed.
      return Listener(
        onPointerMove: (e) => _updateDrag(e.position),
        onPointerUp: (_) => _stopDrag(),
        onPointerCancel: (_) => _stopDrag(),
        child: _mobileEditor(),
      );
    }
    final window = MediaQuery.sizeOf(context);
    return Dialog(
      // The app's 420 px dialog limit is for prompts, not the layout canvas.
      constraints: const BoxConstraints(maxWidth: 1120, maxHeight: 742),
      insetPadding: EdgeInsets.all(window.width < 720 ? 8 : 24),
      backgroundColor: colors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: SizedBox.expand(
        key: const ValueKey('studio-window'),
        child: CallbackShortcuts(
          bindings: {
            for (final meta in [true, false]) ...{
              if (_selection != null &&
                  StudioLayout.repeatable(area, _selection!)) ...{
                SingleActivator(
                  LogicalKeyboardKey.keyC,
                  meta: meta,
                  control: !meta,
                ): () {
                  _copied = (area: area, id: _selection!);
                },
                SingleActivator(
                  LogicalKeyboardKey.keyD,
                  meta: meta,
                  control: !meta,
                ): _copyBlock,
              },
              SingleActivator(
                LogicalKeyboardKey.keyV,
                meta: meta,
                control: !meta,
              ): () {
                final copied = _copied;
                if (copied == null || copied.area != area || _saving) return;
                _insert(
                  _copyId(copied.id, items.toSet()),
                  _selection,
                  after: _selection != null,
                );
              },
              SingleActivator(
                LogicalKeyboardKey.keyZ,
                meta: meta,
                control: !meta,
              ): () =>
                  _step(_undo, _redo),
              SingleActivator(
                LogicalKeyboardKey.keyZ,
                meta: meta,
                control: !meta,
                shift: true,
              ): () =>
                  _step(_redo, _undo),
            },
          },
          child: Focus(
            autofocus: true,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.25,
              child: AbsorbPointer(
                absorbing: _saving,
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    final narrow = bounds.maxWidth < 600;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _toolbar(bounds.maxWidth),
                        const Divider(height: 1),
                        _tabs(bounds.maxWidth),
                        const Divider(height: 1),
                        Expanded(
                          child: Flex(
                            direction: narrow ? Axis.vertical : Axis.horizontal,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: _canvas()),
                              if (narrow)
                                const Divider(height: 1)
                              else
                                const VerticalDivider(width: 1),
                              SizedBox(
                                width: narrow
                                    ? null
                                    : bounds.maxWidth < 780
                                    ? 200
                                    : 244,
                                height: narrow
                                    ? math.min(214.0, bounds.maxHeight * .42)
                                    : null,
                                child: _library(),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _toolbar(double width) => Padding(
    padding: EdgeInsets.symmetric(
      horizontal: width < 520 ? 4 : 16,
      vertical: 9,
    ),
    child: Row(
      children: [
        if (width >= 550) ...[
          Icon(Icons.dashboard_customize_rounded, color: colors.primary),
          const SizedBox(width: 10),
          const Text(
            '自定义布局',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
          ),
        ],
        if (width > 610) const SizedBox(width: 10),
        _profilesMenu(width),
        const Spacer(),
        IconButton(
          tooltip: '撤销',
          onPressed: _undo.isEmpty ? null : () => _step(_undo, _redo),
          icon: const Icon(Icons.undo_rounded, size: 20),
        ),
        IconButton(
          tooltip: '重做',
          onPressed: _redo.isEmpty ? null : () => _step(_redo, _undo),
          icon: const Icon(Icons.redo_rounded, size: 20),
        ),
        IconButton(
          tooltip: '恢复默认',
          onPressed: () {
            _clearSelection();
            _change(draft.reset(area));
          },
          icon: const Icon(Icons.restart_alt_rounded, size: 20),
        ),
        const SizedBox(width: 8),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        const SizedBox(width: 6),
        FilledButton(
          onPressed: _save,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 18),
          ),
          child: _saving
              ? const SizedBox.square(
                  dimension: 15,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(_error ? '重试' : '保存'),
        ),
      ],
    ),
  );

  Widget _tabs(double width) => Padding(
    padding: EdgeInsets.symmetric(
      horizontal: width < 520 ? 4 : 16,
      vertical: 8,
    ),
    child: FittedBox(
      alignment: Alignment.centerLeft,
      fit: BoxFit.scaleDown,
      child: Row(
        spacing: 4,
        children: [
          for (final entry in _areas.entries)
            TextButton.icon(
              key: ValueKey('studio-tab-${entry.key.name}'),
              style: TextButton.styleFrom(
                padding: EdgeInsets.symmetric(horizontal: width < 650 ? 9 : 18),
                backgroundColor: area == entry.key
                    ? colors.secondaryContainer
                    : null,
                foregroundColor: area == entry.key
                    ? colors.onSecondaryContainer
                    : colors.onSurfaceVariant,
              ),
              onPressed: () => setState(() {
                area = entry.key;
                _clearSelection();
              }),
              icon: Icon(entry.value.$2, size: 18),
              label: Text(entry.value.$1),
            ),
        ],
      ),
    ),
  );

  Widget _sizeText() => Text(
    '$size',
    style: TextStyle(color: colors.primary, fontWeight: FontWeight.w700),
  );

  Widget _library() {
    final extras = area.platformOptions
        .followedBy(_scripts[area]!.keys)
        .where((id) => !items.contains(id));
    return ListView(
      key: ValueKey(area),
      controller: _libraryScroll,
      primary: false,
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _mobileNav
                      ? '按钮宽度'
                      : _mobileFeed
                      ? '推荐列数'
                      : _areas[area]!.$3,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (_mobileFeed)
                PopupMenuButton<int>(
                  key: const ValueKey('studio-density'),
                  tooltip: '推荐列数',
                  itemBuilder: (_) => [
                    for (var i = 0; i <= 4; i++)
                      CheckedPopupMenuItem(
                        key: ValueKey('studio-columns-$i'),
                        value: i,
                        checked: (draft.homeColumns ?? 0) == i,
                        child: Text(i == 0 ? '自动' : '$i 列'),
                      ),
                  ],
                  onSelected: (count) =>
                      _change(draft.withHomeColumns(count == 0 ? null : count)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        draft.homeColumns == null && _dragSize == null
                            ? '自动 $_previewColumns 列'
                            : '$_previewColumns 列',
                        style: TextStyle(
                          color: colors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down, size: 18),
                    ],
                  ),
                )
              else if (area == StudioArea.home)
                PopupMenuButton<DesktopFeedDensity>(
                  key: const ValueKey('studio-density'),
                  tooltip: '推荐卡片密度',
                  itemBuilder: (context) => [
                    for (final density in DesktopFeedDensity.values)
                      CheckedPopupMenuItem(
                        value: density,
                        checked: size == density.cardWidth,
                        child: Text(density.label(context)),
                      ),
                  ],
                  onSelected: (density) => _change(
                    draft.withSize(StudioArea.home, density.cardWidth.round()),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _sizeText(),
                      const Icon(Icons.arrow_drop_down, size: 18),
                    ],
                  ),
                )
              else
                _sizeText(),
            ],
          ),
        ),
        Slider(
          key: const ValueKey('studio-size'),
          value: _mobileFeed
              ? _previewColumns.clamp(1, 4).toDouble()
              : size.toDouble(),
          min: _mobileFeed ? 1 : area.platformMin.toDouble(),
          max: _mobileFeed ? 4 : area.platformMax.toDouble(),
          divisions: _mobileFeed ? 3 : area.platformMax - area.platformMin,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          onChanged: (value) => setState(() => _dragSize = value.round()),
          onChangeEnd: (value) {
            setState(() => _dragSize = null);
            _change(
              _mobileFeed
                  ? draft.withHomeColumns(value.round())
                  : draft.withSize(area, value.round()),
            );
          },
        ),
        if (area == StudioArea.home || area == StudioArea.sidebar)
          _compositionTools(),
        const Divider(height: 24),
        for (final id in items) _dropAt(id, _libraryItem(id, true)),
        if (extras.isNotEmpty) ...[
          if (items.isNotEmpty) const Divider(height: 24),
          for (final id in extras) _libraryItem(id, false),
        ],
      ],
    );
  }

  Widget _libraryItem(String id, bool enabled) {
    final locked = _locked(id);
    final (name, icon) = _block(id);
    return _drag(
      id,
      Material(
        color: _isSelected(id) ? colors.secondaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => enabled ? _selectBlock(id) : _toggle(id),
          child: Row(
            children: [
              const SizedBox(width: 4),
              Icon(
                Icons.drag_indicator_rounded,
                size: 17,
                color: colors.outline,
              ),
              const SizedBox(width: 5),
              Icon(
                icon,
                size: 19,
                color: enabled ? colors.onSurface : colors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              if (_multi && enabled && !locked)
                Checkbox(
                  value: _selected.contains(id),
                  onChanged: (_) => _selectBlock(id),
                )
              else if (locked)
                SizedBox.square(
                  dimension: 40,
                  child: Icon(
                    Icons.lock_outline_rounded,
                    size: 15,
                    color: colors.outline,
                  ),
                )
              else
                IconButton(
                  key: ValueKey('studio-toggle-$id'),
                  tooltip: enabled ? '移除$name' : '添加$name',
                  onPressed: () => _toggle(id),
                  icon: Icon(
                    enabled
                        ? Icons.remove_circle_outline
                        : Icons.add_circle_outline,
                    size: 19,
                    color: enabled ? colors.onSurfaceVariant : colors.primary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _drag(String id, Widget child) {
    final (name, icon) = _block(id);
    final data = (area: area, id: id);
    final feedback = FractionalTranslation(
      translation: const Offset(-.5, -.5),
      child: Material(
        elevation: 6,
        color: colors.primary,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              Icon(icon, color: colors.onPrimary, size: 18),
              Text(
                name,
                style: TextStyle(color: colors.onPrimary, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
    final faded = Opacity(opacity: .35, child: child);
    if (StudioLayout.mobile) {
      return LongPressDraggable<_Drag>(
        data: data,
        delay: const Duration(milliseconds: 260),
        onDragStarted: () => _dragging = true,
        onDragEnd: (_) => _stopDrag(),
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: feedback,
        childWhenDragging: faded,
        child: child,
      );
    }
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: Draggable<_Drag>(
        data: data,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: feedback,
        childWhenDragging: faded,
        child: child,
      ),
    );
  }

  Widget _dropAt(String id, Widget child, {bool horizontal = false}) => _Slot(
    area: area,
    id: id,
    horizontal: horizontal,
    onInsert: (source, after) => _insert(source, id, after: after),
    child: child,
  );
}

class _Slot extends StatefulWidget {
  const _Slot({
    required this.area,
    required this.id,
    required this.onInsert,
    required this.horizontal,
    required this.child,
  });
  final StudioArea area;
  final String id;
  final void Function(String, bool) onInsert;
  final bool horizontal;
  final Widget child;

  @override
  State<_Slot> createState() => _SlotState();
}

class _SlotState extends State<_Slot> {
  bool after = false;

  bool _after(Offset global) {
    final box = context.findRenderObject()! as RenderBox;
    final offset = box.globalToLocal(global);
    return widget.horizontal
        ? offset.dx > box.size.width / 2
        : offset.dy > box.size.height / 2;
  }

  @override
  Widget build(BuildContext context) => DragTarget<_Drag>(
    onWillAcceptWithDetails: (details) =>
        details.data.area == widget.area && details.data.id != widget.id,
    onMove: (details) {
      final next = _after(details.offset);
      if (next != after) setState(() => after = next);
    },
    onAcceptWithDetails: (details) =>
        widget.onInsert(details.data.id, _after(details.offset)),
    builder: (context, candidates, rejected) {
      final active = candidates.isNotEmpty;
      final side = BorderSide(
        color: Theme.of(context).colorScheme.primary,
        width: 3,
      );
      return DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: !active
              ? null
              : Border(
                  top: !widget.horizontal && !after ? side : BorderSide.none,
                  bottom: !widget.horizontal && after ? side : BorderSide.none,
                  left: widget.horizontal && !after ? side : BorderSide.none,
                  right: widget.horizontal && after ? side : BorderSide.none,
                ),
        ),
        child: widget.child,
      );
    },
  );
}
