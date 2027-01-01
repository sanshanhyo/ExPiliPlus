import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';
import 'package:yuri/models/common/desktop_sidebar_shortcut.dart';
import 'package:yuri/services/lua/lua_service.dart';
import 'package:yuri/utils/storage_key.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/device_utils.dart';

enum StudioArea {
  home(
    ['header', 'feed'],
    [
      'quick',
      'recent',
      'popular',
      'search',
      'watchLater',
      'favorites',
      'following',
      'live',
      'ranking',
      'bangumi',
      'dynamics',
      'gap',
      'divider',
    ],
    {'header', 'feed'},
    150,
    500,
    240,
  ),
  sidebar(
    ['watchLater', 'messages'],
    [
      'history',
      'favorites',
      'offline',
      'search',
      'subscription',
      'comments',
      'prediction',
      'following',
      'settings',
      'hot',
      'live',
      'ranking',
      'bangumi',
      'gap',
      'divider',
    ],
    {},
    56,
    112,
    64,
  ),
  card(
    ['cover', 'title', 'author', 'date'],
    ['stats'],
    {'cover'},
    12,
    18,
    14,
  ),
  player(
    [
      'prev',
      'play',
      'next',
      'volume',
      'time',
      'space',
      'danmaku',
      'subtitle',
      'speed',
      'quality',
      'settings',
      'wide',
      'mini',
      'pip',
      'fullscreen',
    ],
    [],
    {'play', 'fullscreen'},
    28,
    44,
    34,
  );

  const StudioArea(
    this.defaults,
    this.extras,
    this.requiredItems,
    this.min,
    this.max,
    this.defaultSize,
  );
  final List<String> defaults;
  final List<String> extras;
  final Set<String> requiredItems;
  final int min, max, defaultSize;

  Iterable<String> get options => defaults.followedBy(extras);

  static const _phoneNav = ['home', 'dynamics'];
  static const _tabletNav = ['home', 'dynamics', 'mine'];
  static const _mobileNavigation = [
    ..._tabletNav,
    'search',
    'favorites',
    'history',
    'messages',
    'watchLater',
    'offline',
    'settings',
  ];
  static const _mobileCard = ['cover', 'title', 'stats', 'author', 'date'];
  static const _mobilePlayer = [
    'play',
    'time',
    'prev',
    'next',
    'space',
    'dmChart',
    'superResolution',
    'viewPoints',
    'episode',
    'fit',
    'aiTranslate',
    'subtitle',
    'speed',
    'quality',
    'fullscreen',
  ];

  List<String> get platformDefaults => !StudioLayout.mobile
      ? defaults
      : switch (this) {
          home => defaults,
          sidebar => StudioLayout.tablet ? _tabletNav : _phoneNav,
          card => _mobileCard,
          player => _mobilePlayer,
        };

  Iterable<String> choices(bool mobile) => !mobile
      ? options
      : switch (this) {
          home => options,
          sidebar => _mobileNavigation,
          card => _mobileCard,
          player => _mobilePlayer,
        };

  Iterable<String> get platformOptions => choices(StudioLayout.mobile);
  int get platformMin => StudioLayout.mobile && this == sidebar ? 48 : min;
  int get platformMax => StudioLayout.mobile && this == sidebar ? 80 : max;
  int get platformDefaultSize =>
      StudioLayout.mobile && this == sidebar ? 66 : defaultSize;
  int get platformGap => this == sidebar ? (StudioLayout.mobile ? 20 : 8) : 0;

  String get luaHook => switch (this) {
    home => 'widget',
    sidebar => 'page',
    card => 'card',
    player => 'button',
  };

  Map<String, String> get scriptBlocks => {
    for (final script in LuaService.instance.active(luaHook))
      'lua:${script.id}': script.name,
  };
}

/// A vertical root contains the feed, header and optional groups. The leaf
/// IDs remain flat for compatibility with existing V1 layouts and settings.
@immutable
final class StudioGroup {
  StudioGroup({required this.horizontal, required Iterable<Object> children})
    : children = List.unmodifiable(children);
  final bool horizontal;
  final List<Object> children;

  Iterable<String> get leaves sync* {
    for (final child in children) {
      if (child is StudioGroup) {
        yield* child.leaves;
      } else {
        yield child as String;
      }
    }
  }

  int get depth =>
      1 +
      children.whereType<StudioGroup>().fold<int>(
        0,
        (level, group) => level > group.depth ? level : group.depth,
      );

  Map<String, dynamic> toMap() => {
    'horizontal': horizontal,
    'children': [for (final c in children) c is StudioGroup ? c.toMap() : c],
  };

  static StudioGroup? parse(Object? raw, List<String> expected) {
    if (raw is! Map) return null;
    var index = 0;
    StudioGroup? read(Map data, int depth) {
      final list = data['children'];
      final horizontal = data['horizontal'];
      if (list is! List ||
          horizontal is! bool ||
          depth > 4 ||
          list.length < 2 ||
          list.length > expected.length ||
          (horizontal && (depth == 0 || list.length > 3))) {
        return null;
      }
      final nodes = <Object>[];
      for (final node in list) {
        if (node is Map) {
          final sub = read(node, depth + 1);
          if (sub == null) return null;
          nodes.add(sub);
        } else if (node is String &&
            index < expected.length &&
            node == expected[index++] &&
            (depth == 0 || !StudioArea.home.requiredItems.contains(node))) {
          nodes.add(node);
        } else {
          return null;
        }
      }
      return StudioGroup(horizontal: horizontal, children: nodes);
    }

    final root = read(raw, 0);
    return index == expected.length ? root : null;
  }

  StudioGroup? enclosing(String id) {
    for (final group in children.whereType<StudioGroup>()) {
      if (group.leaves.contains(id)) return group.enclosing(id) ?? group;
    }
    return null;
  }

  /// Replace matching branches, automatically collapsing singleton groups.
  StudioGroup transform(Iterable<Object> Function(Object node) edit) {
    final result = <Object>[];
    for (final child in children) {
      for (final next in edit(child)) {
        if (next is StudioGroup && identical(next, child)) {
          final inner = next.transform(edit);
          if (inner.children.length < 2) {
            result.addAll(inner.children);
          } else {
            result.add(inner);
          }
        } else {
          result.add(next);
        }
      }
    }
    return StudioGroup(horizontal: horizontal, children: result);
  }
}

@immutable
final class StudioLayout {
  const StudioLayout._(
    this._items,
    this._sizes,
    this._gaps,
    this._tree, [
    this.homeColumns,
  ]);
  const StudioLayout() : this._(const {}, const {}, const {}, null);

  final Map<StudioArea, List<String>> _items;
  final Map<StudioArea, int> _sizes;
  final Map<StudioArea, int> _gaps;
  final StudioGroup? _tree;

  /// Explicit column count is independent of legacy adaptive card widths.
  /// Leaving this unset preserves the previous sizing on first launch.
  final int? homeColumns;
  StudioLayout withHomeColumns(int? columns) {
    if (columns == homeColumns ||
        (columns != null && (columns < 1 || columns > 4))) {
      return this;
    }
    return StudioLayout._(_items, _sizes, _gaps, _tree, columns);
  }

  static const storageKey = 'desktopStudioLayoutV1';
  static const mobileStorageKey = 'mobileStudioLayoutV1';
  static bool _mobile = PlatformUtils.isMobile;
  static bool get mobile => _mobile;
  static bool _tablet = false;
  static bool get tablet => _tablet;
  static bool _landscape = false;
  static bool get landscape => _landscape;
  static String get activeStorageKey => mobile ? mobileStorageKey : storageKey;

  static const maxItems = 48;
  static final _active = ValueNotifier(const StudioLayout());
  static ValueListenable<StudioLayout> get listenable => _active;
  static StudioLayout get current => _active.value;
  static StudioBook _book = StudioBook(
    StudioProfiles.initial(const StudioLayout()),
  );
  static StudioBook get book => _book;
  static StudioProfiles get profiles => _book.forDirection(landscape);
  static late Box<dynamic> _store;
  static int _version = 0;

  static void attach(
    Box<dynamic> store, {
    bool? mobile,
    bool? tablet,
    bool? landscape,
  }) {
    _version++;
    _store = store;
    _mobile = mobile ?? PlatformUtils.isMobile;
    _tablet =
        _mobile && (tablet ?? (PlatformUtils.isMobile && DeviceUtils.isTablet));
    _landscape =
        _mobile &&
        (landscape ??
            (PlatformUtils.isMobile &&
                DeviceUtils.size.width > DeviceUtils.size.height));
    final raw = store.get(activeStorageKey);
    _book = StudioBook.fromMap(raw, mobile: _mobile);
    if (raw is! Map || raw[StudioProfiles.independentDefaults] != true) {
      _book = StudioBook(
        _mobile
            ? _book.primary._inheritMobilePreferences(store)
            : _book.primary._inheritLegacyPreferences(store),
        _book.horizontal,
      );
    }
    _scriptRevision = LuaService.instance.revision;
    LuaService.instance
      ..removeListener(_refreshScripts)
      ..addListener(_refreshScripts);
    _publish();
  }

  /// Legacy Lua pins appeared before the feed in every named profile.
  /// Preserve each nested group, including the parked orientation.
  static Future<void> migrateHomePins(List<String> ids) async {
    if (!mobile || ids.isEmpty) return;
    StudioProfiles migrate(StudioProfiles profiles) => StudioProfiles._(
      profiles.name,
      profiles.layouts.map((name, layout) {
        final root = layout.tree(.home);
        final missing = ids.map((id) => 'lua:$id').toSet()
          ..removeAll(root.leaves);
        if (missing.isEmpty) return MapEntry(name, layout);
        final children = [...root.children];
        final remaining = maxItems - root.leaves.length;
        children.insertAll(children.indexOf('feed'), missing.take(remaining));
        return MapEntry(
          name,
          layout.withTree(StudioGroup(horizontal: false, children: children)),
        );
      }),
    );
    await StudioBook(
      migrate(_book.primary),
      _book.horizontal == null ? null : migrate(_book.horizontal!),
      _book._standby == null ? null : migrate(_book._standby!),
      _book._sharedLandscape,
    ).save();
  }

  static void applyOrientation(bool landscape) {
    if (!mobile || landscape == _landscape) return;
    _landscape = landscape;
    if (_book.split) _publish();
  }

  static int _scriptRevision = -1;
  static void _refreshScripts() {
    final revision = LuaService.instance.revision;
    if (_scriptRevision == revision) return;
    _scriptRevision = revision;
    _publish();
  }

  // Persist slot identity independently from the local permissions / install
  // state. Disabled extensions are absent from the live layout, not erased.
  static void _publish() {
    final layout = profiles.active;
    if (!layout._items.values.any((keys) => keys.any(isScript))) {
      _active.value = layout;
      return;
    }
    _active.value = layout.projectScripts(
      (area) => area.scriptBlocks.keys.toSet(),
    );
  }

  @visibleForTesting
  StudioLayout projectScripts(Set<String> Function(StudioArea) available) {
    final resolved = {..._items};
    var tree = _tree;
    for (final entry in _items.entries) {
      final ids = entry.value;
      if (!ids.any(isScript)) continue;
      final active = available(entry.key);
      bool hidden(String id) => isScript(id) && !active.contains(id);
      final retained = ids.where((id) => !hidden(id)).toList();
      resolved[entry.key] = List.unmodifiable(retained);
      if (entry.key == StudioArea.home) {
        tree = tree?.transform(
          (node) => node is String && hidden(node) ? [] : [node],
        );
      }
    }
    return StudioLayout._(resolved, _sizes, _gaps, tree, homeColumns);
  }

  static final _scriptId = RegExp(r'^lua:[a-zA-Z][a-zA-Z0-9_.-]{0,63}$');
  static bool isScript(String id) => id.startsWith('lua:');
  static String scriptId(String id) {
    assert(isScript(id));
    return id.substring(4);
  }

  static String kind(String id) => id.split('#').first;
  static bool repeatable(StudioArea area, String id) =>
      (area == StudioArea.home &&
          !isScript(id) &&
          !{'header', 'feed', 'search'}.contains(kind(id))) ||
      (area == StudioArea.sidebar && {'gap', 'divider'}.contains(kind(id)));

  static bool _valid(StudioArea area, String id, bool mobile) {
    if (isScript(id)) return _scriptId.hasMatch(id);
    if (area.choices(mobile).contains(id)) return true;
    if (id.length > 40 || !repeatable(area, id)) return false;
    final parts = id.split('#');
    return parts.length == 2 &&
        area.choices(mobile).contains(parts.first) &&
        RegExp(r'^[1-9][0-9]{0,3}$').hasMatch(parts.last);
  }

  List<String>? items(StudioArea area) => _items[area];
  List<String> resolvedItems(StudioArea area) =>
      items(area) ?? area.platformDefaults;
  int? size(StudioArea area) => _sizes[area];
  int? gap(StudioArea area) => _gaps[area];
  StudioGroup tree(StudioArea area) =>
      (area == StudioArea.home ? _tree : null) ??
      StudioGroup(
        horizontal: false,
        children: items(area) ?? area.platformDefaults,
      );

  StudioLayout withItems(
    StudioArea area,
    Iterable<String> items, {
    bool? mobile,
  }) {
    final handheld = mobile ?? StudioLayout.mobile;
    final valid = items.where((id) => _valid(area, id, handheld)).toSet();
    if (handheld &&
        area == StudioArea.sidebar &&
        !valid.contains('home') &&
        !valid.contains('dynamics')) {
      return this;
    }
    if (!valid.containsAll(area.requiredItems) || valid.length > maxItems) {
      return this;
    }
    if (listEquals(valid.toList(), _items[area])) return this;
    return StudioLayout._(
      {..._items, area: List.unmodifiable(valid)},
      _sizes,
      _gaps,
      area == StudioArea.home ? null : _tree,
      homeColumns,
    );
  }

  StudioLayout withTree(StudioGroup root, {bool? mobile}) {
    final ids = root.leaves.toList();
    if (ids.length > maxItems ||
        ids.toSet().length != ids.length ||
        !ids.toSet().containsAll(StudioArea.home.requiredItems) ||
        ids.any(
          (id) => !_valid(StudioArea.home, id, mobile ?? StudioLayout.mobile),
        ) ||
        StudioGroup.parse(root.toMap(), ids) == null) {
      return this;
    }
    return StudioLayout._(
      {..._items, StudioArea.home: List.unmodifiable(ids)},
      _sizes,
      _gaps,
      root.children.any((child) => child is StudioGroup) ? root : null,
      homeColumns,
    );
  }

  StudioLayout withSize(StudioArea area, int size, {bool? mobile}) {
    final nav = (mobile ?? StudioLayout.mobile) && area == StudioArea.sidebar;
    final value = nav ? size.clamp(48, 80) : size.clamp(area.min, area.max);
    if (_sizes[area] == value) return this;
    return StudioLayout._(
      _items,
      {..._sizes, area: value},
      _gaps,
      _tree,
      homeColumns,
    );
  }

  StudioLayout withGap(StudioArea area, int gap) {
    if (area != StudioArea.home && area != StudioArea.sidebar) return this;
    final value = gap.clamp(0, 32);
    if (_gaps[area] == value) return this;
    return StudioLayout._(
      _items,
      _sizes,
      {..._gaps, area: value},
      _tree,
      homeColumns,
    );
  }

  StudioLayout withDefaultSize(StudioArea area) => _sizes.containsKey(area)
      ? StudioLayout._(
          _items,
          {..._sizes}..remove(area),
          _gaps,
          _tree,
          homeColumns,
        )
      : this;
  StudioLayout withDefaultItems(StudioArea area) => _items.containsKey(area)
      ? StudioLayout._(
          {..._items}..remove(area),
          _sizes,
          _gaps,
          area == StudioArea.home ? null : _tree,
          homeColumns,
        )
      : this;

  StudioLayout reset(StudioArea area) {
    final base = area == StudioArea.home ? withHomeColumns(null) : this;
    final cleaned = base.withDefaultSize(area).withDefaultItems(area);
    return !_gaps.containsKey(area)
        ? cleaned
        : StudioLayout._(
            cleaned._items,
            cleaned._sizes,
            {..._gaps}..remove(area),
            cleaned._tree,
            cleaned.homeColumns,
          );
  }

  factory StudioLayout.fromMap(Object? raw, {bool? mobile}) {
    final handheld = mobile ?? StudioLayout.mobile;
    var result = const StudioLayout();
    if (raw is! Map) return result;
    for (final area in StudioArea.values) {
      final data = raw[area.name];
      if (data is! Map) continue;
      if (data['items'] case final List items) {
        if (items.length <= maxItems &&
            (items.isEmpty ||
                items.whereType<String>().any(
                  (id) => _valid(area, id, handheld),
                ))) {
          result = result.withItems(
            area,
            items.whereType<String>(),
            mobile: handheld,
          );
        }
      }
      if (handheld && area == StudioArea.home && data['columns'] is int) {
        result = result.withHomeColumns(data['columns'] as int);
      }
      if (data['size'] case final int size) {
        result = result.withSize(area, size, mobile: handheld);
      }
      if (data['gap'] case final int gap) result = result.withGap(area, gap);
      if (area == StudioArea.home && result.items(area) != null) {
        final tree = StudioGroup.parse(data['tree'], result.items(area)!);
        if (tree != null) result = result.withTree(tree, mobile: handheld);
      }
    }
    // A V1 layout may outlive its bundled source, even when the script
    // never saved state. Keep all other unavailable slots for reactivation.
    if (result._items.values.any((list) => list.any(_retiredSlots.contains))) {
      final installed = LuaService.instance.scripts
          .map((s) => 'lua:${s.id}')
          .toSet();
      result = result.projectScripts(
        (area) => result
            .resolvedItems(area)
            .where(
              (id) => !_retiredSlots.contains(id) || installed.contains(id),
            )
            .toSet(),
      );
    }
    return result;
  }

  static const _retiredSlots = {
    'lua:yuri.dice',
    'lua:yuri.cinema',
    'lua:yuri.longread',
    'lua:yuri.replay',
    'lua:yuri.study',
    'lua:yuri.time',
  };

  Map<String, dynamic> toMap() => {
    for (final area in StudioArea.values)
      if (_items.containsKey(area) ||
          _sizes.containsKey(area) ||
          _gaps.containsKey(area) ||
          (area == StudioArea.home && homeColumns != null))
        area.name: {
          if (area == StudioArea.home && homeColumns != null)
            'columns': homeColumns,
          if (_items.containsKey(area)) 'items': _items[area],
          if (_sizes.containsKey(area)) 'size': _sizes[area],
          if (_gaps.containsKey(area)) 'gap': _gaps[area],
          if (area == StudioArea.home && _tree != null) 'tree': _tree.toMap(),
        },
  };

  Future<void> save() => profiles.update(this).save();
}

/// The active profile remains in the original V1 fields. Older builds can read
/// it, and Hive writes the active profile and all alternatives atomically.
@immutable
final class StudioProfiles {
  StudioProfiles._(this.name, Map<String, StudioLayout> layouts)
    : layouts = Map.unmodifiable(layouts);
  factory StudioProfiles.initial(StudioLayout layout) =>
      StudioProfiles._('我的布局', {'我的布局': layout});
  static const limit = 24;
  static const independentDefaults = 'independentDefaults';
  static const legacyFeedWidthKey = 'desktopRecommendCardWidth';
  final String name;
  final Map<String, StudioLayout> layouts;
  StudioLayout get active => layouts[name]!;

  factory StudioProfiles.fromMap(Object? raw, {bool? mobile}) {
    final active = StudioLayout.fromMap(raw, mobile: mobile);
    if (raw is! Map || raw['active'] is! String || raw['profiles'] is! Map) {
      return StudioProfiles.initial(active);
    }
    final name = (raw['active'] as String).trim();
    if (name.isEmpty || name.length > 64) return StudioProfiles.initial(active);
    final result = <String, StudioLayout>{};
    for (final entry in (raw['profiles'] as Map).entries) {
      if (result.length >= limit - 1) break;
      if (entry.key is! String || entry.value is! Map) continue;
      final key = (entry.key as String).trim();
      if (key.isNotEmpty && key.length <= 64 && key != name) {
        result[key] = StudioLayout.fromMap(entry.value, mobile: mobile);
      }
    }
    result[name] = active;
    return StudioProfiles._(name, result);
  }

  // Resolve inherited preferences on the old profiles only. No writes until
  // Save. A new or reset profile must never re-inherit retired preferences.
  StudioProfiles _inheritLegacyPreferences(Box<dynamic> store) {
    final rawItems = store.get(SettingBoxKey.desktopSidebarShortcuts);
    final watchLater = store.get(SettingBoxKey.showDesktopWatchLaterShortcut);
    final sidebar = rawItems is List || watchLater == false
        ? DesktopSidebarShortcut.resolve(
            rawItems,
            showWatchLater: watchLater != false,
          ).map((item) => item.name).toList()
        : null;
    int? widthOf(dynamic value) =>
        value is num &&
            value >= StudioArea.home.min &&
            value <= StudioArea.home.max
        ? value.round()
        : null;
    final width =
        widthOf(store.get(legacyFeedWidthKey)) ??
        widthOf(store.get(SettingBoxKey.recommendCardWidth));
    if (width == null && sidebar == null) return this;
    return StudioProfiles._(
      name,
      layouts.map((key, layout) {
        if (sidebar != null && layout.items(.sidebar) == null) {
          layout = layout.withItems(.sidebar, sidebar);
        }
        if (width != null && layout.size(.home) == null) {
          layout = layout.withSize(.home, width);
        }
        return MapEntry(key, layout);
      }),
    );
  }

  StudioProfiles _inheritMobilePreferences(Box<dynamic> store) {
    final order = store.get(SettingBoxKey.navBarSort);
    final width = store.get(SettingBoxKey.recommendCardWidth);
    const names = ['home', 'dynamics', 'mine'];
    final navigation = <String>{
      if (order is List)
        for (final index in order.whereType<int>())
          if (index >= 0 && index < (StudioLayout.tablet ? 3 : 2)) names[index],
    };
    return StudioProfiles._(
      name,
      layouts.map((key, layout) {
        if (navigation.isNotEmpty && layout.items(.sidebar) == null) {
          layout = layout.withItems(.sidebar, navigation);
        }
        if (width is num &&
            width >= StudioArea.home.min &&
            width <= StudioArea.home.max &&
            layout.size(.home) == null) {
          layout = layout.withSize(.home, width.round());
        }
        return MapEntry(key, layout);
      }),
    );
  }

  StudioProfiles update(StudioLayout layout) => identical(active, layout)
      ? this
      : StudioProfiles._(name, {...layouts, name: layout});
  StudioProfiles select(String key) => layouts.containsKey(key) && key != name
      ? StudioProfiles._(key, layouts)
      : this;
  StudioProfiles add(String key, {bool copy = true}) {
    key = key.trim();
    if (key.isEmpty ||
        key.length > 64 ||
        layouts.containsKey(key) ||
        layouts.length >= limit) {
      return this;
    }
    return StudioProfiles._(key, {
      ...layouts,
      key: copy ? active : const StudioLayout(),
    });
  }

  StudioProfiles rename(String key) {
    key = key.trim();
    if (key.isEmpty || key.length > 64 || layouts.containsKey(key)) return this;
    return StudioProfiles._(key, {
      for (final entry in layouts.entries)
        (entry.key == name ? key : entry.key): entry.value,
    });
  }

  StudioProfiles delete() {
    if (layouts.length < 2) return this;
    final rest = {...layouts}..remove(name);
    return StudioProfiles._(rest.keys.first, rest);
  }

  Map<String, dynamic> toMap() => {
    ...active.toMap(),
    'active': name,
    'profiles': {
      for (final entry in layouts.entries)
        if (entry.key != name) entry.key: entry.value.toMap(),
    },
  };

  Future<void> save() =>
      StudioLayout.book.update(this, StudioLayout.landscape).save();
}

/// One atomic record. Turning off split mode uses the current direction for
/// both orientations. All edits remain in the editor history until saved.
@immutable
final class StudioBook {
  const StudioBook(
    this.primary, [
    this.horizontal,
    this._standby,
    this._sharedLandscape = false,
  ]);
  // Joining orientations parks the other library. If the user later splits
  // them again both libraries, including inactive named profiles, come back.
  final StudioProfiles? _standby;
  final bool _sharedLandscape;
  final StudioProfiles primary;
  final StudioProfiles? horizontal;
  bool get split => horizontal != null;
  StudioProfiles forDirection(bool landscape) =>
      landscape ? horizontal ?? primary : primary;

  factory StudioBook.fromMap(Object? raw, {required bool mobile}) => StudioBook(
    StudioProfiles.fromMap(raw, mobile: mobile),
    mobile && raw is Map && raw['landscape'] is Map
        ? StudioProfiles.fromMap(raw['landscape'], mobile: true)
        : null,
    mobile && raw is Map && raw['landscape'] is! Map && raw['standby'] is Map
        ? StudioProfiles.fromMap(raw['standby'], mobile: true)
        : null,
    mobile && raw is Map && raw['sharedLandscape'] == true,
  );

  StudioBook update(StudioProfiles next, bool landscape) {
    if (identical(next, forDirection(landscape))) return this;
    return split && landscape
        ? StudioBook(primary, next)
        : StudioBook(next, horizontal, _standby, _sharedLandscape);
  }

  StudioBook separate() {
    if (split) return this;
    final previous = _standby ?? primary;
    return _sharedLandscape
        ? StudioBook(previous, primary)
        : StudioBook(primary, previous);
  }

  StudioBook link(bool landscape) => !split
      ? this
      : StudioBook(
          forDirection(landscape),
          null,
          forDirection(!landscape),
          landscape,
        );
  Map<String, dynamic> toMap() => {
    ...primary.toMap(),
    if (horizontal case final value?) 'landscape': value.toMap(),
    if (_standby case final value?) ...{
      'standby': value.toMap(),
      'sharedLandscape': _sharedLandscape,
    },
  };

  Future<void> save() async {
    final version = ++StudioLayout._version;
    await StudioLayout._store.put(StudioLayout.activeStorageKey, {
      ...toMap(),
      StudioProfiles.independentDefaults: true,
    });
    if (version != StudioLayout._version) return;
    StudioLayout._book = this;
    StudioLayout._publish();
  }
}
