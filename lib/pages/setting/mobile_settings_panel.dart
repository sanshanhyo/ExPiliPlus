import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPage, CupertinoRouteTransitionMixin;
import 'package:yuri/common/widgets/visual_effects.dart';
import 'package:get/get.dart' show Get, Transition, GetNavigation;
import 'package:yuri/common/widgets/dialog/dialog.dart';
import 'package:yuri/common/widgets/glass_surface.dart';
import 'package:yuri/common/widgets/loading_widget/http_error.dart';
import 'package:yuri/pages/setting/desktop/desktop_settings_catalog.dart';
import 'package:yuri/pages/studio/studio_editor.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/storage.dart';
import 'package:material_ui/material_ui.dart';

/// Keep the outer sheet stationary while the category route owns the sole
/// horizontal transition, including interactive swipe-back cancellation.
class _SettingsPage extends CupertinoPage<void> {
  const _SettingsPage({required super.child, required super.key});

  @override
  Route<void> createRoute(BuildContext context) => _SettingsRoute(this);
}

class _SettingsRoute extends PageRoute<void>
    with CupertinoRouteTransitionMixin<void> {
  _SettingsRoute(_SettingsPage page) : super(settings: page);

  @override
  Widget buildContent(BuildContext context) =>
      (settings as _SettingsPage).child;

  @override
  bool get maintainState => true;

  @override
  String? get title => null;

  bool get _reduced =>
      Get.defaultTransition == Transition.noTransition ||
      VisualEffects.read(navigator?.context).reduced ||
      WidgetsBinding
          .instance
          .platformDispatcher
          .accessibilityFeatures
          .disableAnimations;

  @override
  Duration get transitionDuration => _reduced
      ? Duration.zero
      : VisualEffects.read(navigator?.context).duration(270);
  @override
  Duration get reverseTransitionDuration => _reduced
      ? Duration.zero
      : VisualEffects.read(navigator?.context).duration(230);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final reduced = _reduced || MediaQuery.disableAnimationsOf(context);
    return super.buildTransitions(
      context,
      reduced ? kAlwaysCompleteAnimation : animation,
      reduced ? kAlwaysDismissedAnimation : secondaryAnimation,
      child,
    );
  }
}

class MobileSettingsPanel extends StatefulWidget {
  const MobileSettingsPanel({super.key, this.autofocusSearch = false});
  final bool autofocusSearch;

  @override
  State<MobileSettingsPanel> createState() => _MobileSettingsPanelState();
}

class _MobileSettingsPanelState extends State<MobileSettingsPanel> {
  final _search = TextEditingController();
  final _list = ScrollController();
  final _focus = FocusNode();
  final _nav = GlobalKey<NavigatorState>();
  final _subscriptions = <StreamSubscription<dynamic>>[];
  DesktopSettingsCatalog? _catalog;
  DesktopSettingsCategoryId? _selected;
  String? _target;
  String _query = '';
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    for (final box in [
      GStorage.setting,
      GStorage.video,
      GStorage.localCache,
      Accounts.account,
    ]) {
      _subscriptions.add(
        box.watch().listen((_) {
          if (mounted) setState(() => _catalog = null);
        }),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _catalog = null;
  }

  @override
  void dispose() {
    for (final sub in _subscriptions) {
      unawaited(sub.cancel());
    }
    _list.dispose();
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _select(
    DesktopSettingsCategory category, [
    DesktopSettingsEntry? entry,
  ]) {
    _focus.unfocus();
    setState(() {
      _selected = category.id;
      _target = entry?.id;
      _revision++;
    });
  }

  void _clear() {
    _search.clear();
    setState(() => _query = '');
  }

  @override
  Widget build(BuildContext context) {
    final catalog = _catalog ??= DesktopSettingsCatalog.mobile(context);
    final selected = catalog.categories.firstWhere(
      (c) => c.id == _selected,
      orElse: () => catalog.categories.first,
    );
    final colors = ColorScheme.of(context);
    return Scaffold(
      backgroundColor: Colors.black26,
      body: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Material(
            color: colors.surface,
            clipBehavior: Clip.antiAlias,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
            child: LayoutBuilder(
              builder: (context, size) {
                final wide = size.maxWidth >= 720;
                final detail = _Detail(
                  key: ValueKey(selected.id),
                  category: selected,
                  target: _target,
                  revision: _revision,
                  wide: wide,
                  onRestore: () => setState(() => _catalog = null),
                );
                final directory = _directory(
                  catalog,
                  wide ? selected.id : null,
                );
                return PopScope(
                  canPop: _query.isEmpty || (!wide && _selected != null),
                  onPopInvokedWithResult: (didPop, _) {
                    if (!didPop && (wide || _selected == null)) _clear();
                  },
                  child: wide
                      ? Row(
                          children: [
                            SizedBox(width: 298, child: directory),
                            const VerticalDivider(width: 1),
                            Expanded(child: detail),
                          ],
                        )
                      : NavigatorPopHandler(
                          onPopWithResult: (result) {
                            if (_nav.currentState?.canPop() == true) {
                              _nav.currentState!.pop();
                            }
                          },
                          child: Navigator(
                            key: _nav,
                            pages: [
                              _SettingsPage(
                                key: const ValueKey('directory'),
                                child: directory,
                              ),
                              if (_selected != null)
                                _SettingsPage(
                                  key: ValueKey(selected.id),
                                  child: detail,
                                ),
                            ],
                            onDidRemovePage: (page) {
                              if (mounted &&
                                  _selected != null &&
                                  page.key == ValueKey(_selected!)) {
                                setState(() {
                                  _selected = null;
                                  _target = null;
                                });
                              }
                            },
                          ),
                        ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _directory(
    DesktopSettingsCatalog catalog,
    DesktopSettingsCategoryId? selected,
  ) {
    final l = context.l10n;
    final results = catalog.search(_query);
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context);
    final layoutArea = StudioButton.matchMobileSearch(_query);
    Widget layoutEntry(StudioArea area) => ListTile(
      key: const ValueKey('mobile-settings-layout'),
      leading: const Icon(StudioButton.icon, size: 22),
      title: const Text(StudioButton.title),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () {
        _focus.unfocus();
        unawaited(StudioButton.open(context, initialArea: area));
      },
    );
    return Material(
      color: theme.colorScheme.surface,
      child: Column(
        children: [
          _Header(
            title: l.settingsTitle,
            close: true,
            onBack: () => Navigator.of(context).pop(),
            trailing: IconButton.filledTonal(
              tooltip: l.settingsSearch,
              icon: const Icon(Icons.search),
              onPressed: () {
                if (_list.hasClients) _list.jumpTo(0);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _focus.requestFocus();
                });
              },
            ),
          ),
          Expanded(
            child: ListView(
              key: const PageStorageKey('settings-directory'),
              controller: _list,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(
                16,
                4,
                16,
                MediaQuery.viewPaddingOf(context).bottom + 32,
              ),
              children: [
                TextField(
                  key: const ValueKey('mobile-settings-search'),
                  focusNode: _focus,
                  controller: _search,
                  autofocus: widget.autofocusSearch,
                  textInputAction: TextInputAction.search,
                  onChanged: (text) => setState(() => _query = text.trim()),
                  decoration: glassInput(
                    context,
                    InputDecoration(
                      hintText: l.settingsSearch,
                      prefixIcon: const Icon(Icons.search_rounded),
                      isDense: true,
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              onPressed: _clear,
                              icon: const Icon(Icons.cancel_outlined),
                            ),
                    ),
                    radius: 40,
                  ),
                ),
                if (_query.isEmpty)
                  for (final group in DesktopSettingsGroup.values) ...[
                    _Heading(group.title(context)),
                    _Group(
                      children: [
                        for (final c in catalog.categories.where(
                          (e) => e.group == group,
                        )) ...[
                          ListTile(
                            key: ValueKey('category-${c.id.name}'),
                            leading: Icon(c.icon, size: 22),
                            title: Text(c.title),
                            selected: c.id == selected,
                            selectedTileColor: theme.colorScheme.primary
                                .withValues(alpha: .1),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => _select(c),
                          ),
                          if (c.id == .enhancements) layoutEntry(.home),
                        ],
                      ],
                    ),
                  ]
                else if (results.isEmpty && layoutArea == null)
                  HttpError(
                    isSliver: false,
                    scene: GlassScene.search,
                    subtitle:
                        locale.languageCode == 'zh' &&
                            locale.scriptCode != 'Hant'
                        ? l.settingsSearchEmptyHint
                        : null,
                  )
                else ...[
                  const SizedBox(height: 16),
                  if (layoutArea != null) layoutEntry(layoutArea),
                  for (final r in results)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      title: Text(r.entry.title),
                      subtitle: Text(
                        [
                          r.category.title,
                          r.section.title,
                        ].where((s) => s.isNotEmpty).join('  ›  '),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _select(r.category, r.entry),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.onBack,
    this.close = false,
    this.trailing,
  });
  final String title;
  final VoidCallback onBack;
  final bool close;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    child: Row(
      children: [
        SizedBox(
          width: 48,
          child: IconButton.filledTonal(
            tooltip: close
                ? MaterialLocalizations.of(context).closeButtonTooltip
                : MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: onBack,
            icon: Icon(
              close ? Icons.close_rounded : Icons.arrow_back_ios_new_rounded,
              size: 21,
            ),
          ),
        ),
        Expanded(
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        SizedBox(width: 48, child: trailing),
      ],
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.title);
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 22, 14, 9),
    child: Text(
      title,
      style: Theme.of(context).textTheme.labelLarge
          ?.copyWith(color: ColorScheme.of(context).onSurfaceVariant),
    ),
  );
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    return Material(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(23),
        side: BorderSide(
          color: colors.outlineVariant.withValues(alpha: .45),
          width: .7,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      color: colors.surfaceContainerHigh,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i != 0)
              Divider(
                height: 1,
                indent: 16,
                color: colors.outlineVariant.withValues(alpha: .45),
              ),
            child,
          ],
        ],
      ),
    );
  }
}

class _Detail extends StatefulWidget {
  const _Detail({
    super.key,
    required this.category,
    required this.target,
    required this.revision,
    required this.wide,
    required this.onRestore,
  });
  final DesktopSettingsCategory category;
  final String? target;
  final int revision;
  final bool wide;
  final VoidCallback onRestore;
  @override
  State<_Detail> createState() => _DetailState();
}

class _DetailState extends State<_Detail> {
  final _targetKey = GlobalKey();
  bool _advanced = false;
  bool _busy = false;
  int _restored = 0;

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(_Detail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revision != oldWidget.revision) _reveal();
  }

  void _reveal() {
    if (widget.target == null) return;
    _advanced = widget.category.sections.any(
      (s) => s.entries.any((e) => e.id == widget.target && e.isAdvanced),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final row = _targetKey.currentContext;
      if (row != null) unawaited(Scrollable.ensureVisible(row, alignment: .27));
    });
  }

  Future<void> _restore([DesktopSettingsEntry? entry]) async {
    if (_busy) return;
    final l = context.l10n;
    final category = widget.category;
    final accepted = await showConfirmDialog(
      context: context,
      title: Text(
        entry == null
            ? l.desktopSettingsRestoreCategory
            : l.desktopSettingsRestoreItem,
      ),
      content: Text(entry?.title ?? l.desktopSettingsRestoreCategoryConfirm),
    );
    if (!accepted || !mounted) return;
    setState(() => _busy = true);
    try {
      if (entry != null) {
        await entry.restoreDefault(context);
      } else if (category.restoreAll case final restore?) {
        await restore();
      } else {
        var restart = false;
        for (final section in category.sections) {
          for (final item in section.entries) {
            if (!mounted) return;
            if (!item.isModified) continue;
            await item.restoreDefault(context, notifyRestart: false);
            restart |= item.requiresRestart;
          }
        }
        if (restart && mounted) showDesktopSettingsRestartNotice(context);
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _restored++;
        });
        widget.onRestore();
      }
    }
  }

  Widget _entry(DesktopSettingsEntry entry) {
    final found = entry.id == widget.target;
    return Material(
      key: found ? _targetKey : ValueKey(entry.id),
      color: found
          ? ColorScheme.of(context).primary.withValues(alpha: .13)
          : Colors.transparent,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onLongPress: entry.isModified && !_busy ? () => _restore(entry) : null,
        child: KeyedSubtree(
          key: ValueKey(_restored),
          child: entry.builder?.call(context) ?? entry.model!.widget,
        ),
      ),
    );
  }

  List<Widget> _groups(bool advanced) => [
    for (final section in widget.category.sections)
      if (section.entries.any((e) => e.isAdvanced == advanced)) ...[
        if (section.title.isNotEmpty)
          _Heading(section.title)
        else
          const SizedBox(height: 12),
        _Group(
          children: [
            for (final e in section.entries.where(
              (e) => e.isAdvanced == advanced,
            ))
              _entry(e),
          ],
        ),
      ],
  ];

  @override
  Widget build(BuildContext context) {
    final c = widget.category;
    final modified = c.sections.any((s) => s.entries.any((e) => e.isModified));
    final advanced = c.sections.any((s) => s.entries.any((e) => e.isAdvanced));
    final l = context.l10n;
    return Material(
      color: ColorScheme.of(context).surface,
      child: Column(
        children: [
          if (!widget.wide)
            _Header(title: c.title, onBack: () => Navigator.of(context).pop())
          else
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                c.title,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          Expanded(
            child:
                c.bodyBuilder?.call(context) ??
                SingleChildScrollView(
                  key: PageStorageKey(c.id),
                  padding: EdgeInsets.fromLTRB(
                    16,
                    0,
                    16,
                    MediaQuery.viewPaddingOf(context).bottom + 32,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ..._groups(false),
                      if (advanced) ...[
                        const SizedBox(height: 16),
                        _Group(
                          children: [
                            ListTile(
                              title: Text(l.desktopSettingsAdvanced),
                              trailing: Icon(
                                _advanced
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                              ),
                              onTap: () =>
                                  setState(() => _advanced = !_advanced),
                            ),
                          ],
                        ),
                        if (_advanced) ..._groups(true),
                      ],
                      if (modified) ...[
                        const SizedBox(height: 22),
                        TextButton.icon(
                          onPressed: _busy ? null : _restore,
                          icon: const Icon(Icons.restore_rounded),
                          label: Text(l.desktopSettingsRestoreCategory),
                        ),
                      ],
                    ],
                  ),
                ),
          ),
        ],
      ),
    );
  }
}
