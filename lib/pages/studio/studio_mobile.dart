part of 'studio_editor.dart';

extension _MobileEditor on _StudioEditorState {
  Widget _mobileEditor() => Dialog.fullscreen(
    backgroundColor: colors.surface,
    child: SafeArea(
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: AbsorbPointer(
          absorbing: _saving,
          child: LayoutBuilder(
            key: const ValueKey('studio-window'),
            builder: (context, bounds) {
              final wide = bounds.maxWidth >= 625;
              return Column(
                children: [
                  _mobileToolbar(bounds.maxWidth),
                  _mobileTabs(),
                  const Divider(height: 1),
                  Expanded(
                    child: wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: _canvas()),
                              const VerticalDivider(width: 1),
                              SizedBox(
                                width: math.min(300, bounds.maxWidth * .36),
                                child: _library(),
                              ),
                            ],
                          )
                        : LayoutBuilder(
                            builder: (context, size) {
                              final height = size.maxHeight;
                              return ColoredBox(
                                color: colors.surfaceContainerLow,
                                child: Column(
                                  children: [
                                    Expanded(child: _canvas()),
                                    SizedBox(
                                      height: height * _drawerFraction,
                                      child: Material(
                                        color: colors.surface,
                                        elevation: 3,
                                        borderRadius:
                                            const BorderRadius.vertical(
                                              top: Radius.circular(22),
                                            ),
                                        clipBehavior: Clip.antiAlias,
                                        child: Column(
                                          children: [
                                            GestureDetector(
                                              key: const ValueKey(
                                                'studio-grip',
                                              ),
                                              behavior: HitTestBehavior.opaque,
                                              onTap: () => _redraw(
                                                () => _drawerFraction =
                                                    _drawerFraction > .5
                                                    ? .43
                                                    : .7,
                                              ),
                                              onVerticalDragUpdate: (details) =>
                                                  _redraw(() {
                                                    _drawerFraction =
                                                        (_drawerFraction -
                                                                details
                                                                        .delta
                                                                        .dy /
                                                                    height)
                                                            .clamp(.23, .75);
                                                  }),
                                              child: SizedBox(
                                                height: 28,
                                                width: double.infinity,
                                                child: Center(
                                                  child: Container(
                                                    width: 38,
                                                    height: 4,
                                                    decoration: BoxDecoration(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            20,
                                                          ),
                                                      color:
                                                          colors.outlineVariant,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            Expanded(child: _library()),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );

  Widget _mobileToolbar(double width) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
    child: Row(
      children: [
        IconButton(
          tooltip: '取消',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close_rounded, size: 21),
        ),
        Expanded(child: _profilesMenu(width)),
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
        IconButton.filled(
          tooltip: _error ? '重试' : '保存',
          onPressed: _save,
          icon: _saving
              ? const SizedBox.square(
                  dimension: 17,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(_error ? Icons.refresh : Icons.check_rounded, size: 21),
        ),
      ],
    ),
  );

  Widget _mobileTabs() => Padding(
    padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
    child: Row(
      spacing: 3,
      children: [
        for (final entry in _areas.entries)
          Expanded(
            child: TextButton(
              key: ValueKey('studio-tab-${entry.key.name}'),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                foregroundColor: area == entry.key
                    ? colors.onSecondaryContainer
                    : colors.onSurfaceVariant,
                backgroundColor: area == entry.key
                    ? colors.secondaryContainer
                    : null,
              ),
              onPressed: () => _redraw(() {
                area = entry.key;
                _clearSelection();
              }),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  entry.key == StudioArea.sidebar ? '导航栏' : entry.value.$1,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _mobileTopBar({required bool detached}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    child: Row(
      spacing: 10,
      children: [
        CircleAvatar(
          key: const ValueKey('studio-phone-avatar'),
          radius: 14,
          backgroundColor: colors.secondaryContainer,
          child: const Icon(Icons.person, size: 18),
        ),
        Expanded(
          child: detached
              ? const Align(
                  alignment: Alignment.centerRight,
                  child: Icon(Icons.search, size: 20),
                )
              : _homePreview('search', 1),
        ),
        const Icon(
          Icons.mail_outline,
          key: ValueKey('studio-phone-messages'),
          size: 22,
        ),
      ],
    ),
  );

  Widget _mobileChannels() {
    final tabs = resolveHomeTabs(
      GStorage.setting.get(SettingBoxKey.tabBarSort),
      HomeTabType.values,
    );
    if (tabs.length < 2) return const SizedBox(height: 6);
    final selected = tabs.contains(HomeTabType.rcmd)
        ? HomeTabType.rcmd
        : tabs.first;
    final locale = Localizations.of<AppLocalizations>(
      context,
      AppLocalizations,
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      primary: false,
      child: Row(
        spacing: 14,
        children: [
          for (final tab in tabs)
            Text(
              locale == null ? tab.label : tab.localizedLabel(locale),
              key: ValueKey('studio-channel-${tab.name}'),
              style: TextStyle(
                fontWeight: selected == tab ? FontWeight.w700 : FontWeight.w400,
                color: selected == tab
                    ? colors.primary
                    : colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }

  Widget _mobileNavigation(double width) {
    final rail = _verticalRail;
    final slot = mobileNavigationSlot(
      rail,
      size.toDouble(),
      _spacing.toDouble(),
    );
    final selected = items.firstWhere(
      (id) =>
          id == 'home' ||
          id == 'dynamics' ||
          (StudioLayout.tablet && id == 'mine'),
      orElse: () => 'home',
    );
    final navigation = Material(
      color: colors.surfaceContainer,
      child: SingleChildScrollView(
        primary: false,
        scrollDirection: rail ? Axis.vertical : Axis.horizontal,
        child: Flex(
          key: const ValueKey('studio-phone-navigation'),
          direction: rail ? Axis.vertical : Axis.horizontal,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (rail) ...[
              const SizedBox(height: 8),
              const CircleAvatar(
                radius: 17,
                child: Icon(Icons.person, size: 18),
              ),
              const SizedBox(height: 8),
              const SizedBox(height: 48, child: Icon(Icons.mail_outline)),
              const SizedBox(height: 48, child: Icon(Icons.search_outlined)),
            ],
            for (final id in items)
              _piece(
                id,
                SizedBox.fromSize(
                  size: slot,
                  child: Center(
                    child: Container(
                      width: size.toDouble(),
                      height: 44,
                      decoration: ShapeDecoration(
                        color: id == selected
                            ? colors.onSurface.withValues(alpha: .09)
                            : Colors.transparent,
                        shape: const StadiumBorder(),
                      ),
                      child: Icon(
                        _block(id).$2,
                        size: 25,
                        color: id == selected
                            ? colors.onSurface
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                horizontal: !rail,
              ),
          ],
        ),
      ),
    );
    final feed = Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        spacing: 12,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!rail)
            _mobileTopBar(
              detached: draft.resolvedItems(.home).contains('search'),
            ),
          _mobileChannels(),
          Row(
            spacing: 8,
            children: [
              for (var i = 0; i < _previewColumns; i++)
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 5,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 68),
                        child: _cover(i),
                      ),
                      _line(5),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    return SizedBox(
      width: width,
      child: rail
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                navigation,
                Expanded(child: feed),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [feed, navigation],
            ),
    );
  }
}
