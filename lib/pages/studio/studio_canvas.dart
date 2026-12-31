part of 'studio_editor.dart';

extension _StudioCanvas on _StudioEditorState {
  Widget _canvas() => DragTarget<_Drag>(
    onWillAcceptWithDetails: (details) =>
        details.data.area == area && !items.contains(details.data.id),
    onAcceptWithDetails: (details) => _toggle(details.data.id),
    builder: (context, incoming, _) => ColoredBox(
      color: colors.surfaceContainerLow,
      child: CustomPaint(
        painter: _Grid(colors.outline.withValues(alpha: .19)),
        child: LayoutBuilder(
          builder: (context, bounds) {
            final inset = bounds.maxWidth < 440 ? 12.0 : 24.0;
            final width = math.max(1.0, bounds.maxWidth - 2 * inset);
            return SingleChildScrollView(
              key: ValueKey('studio-canvas-${area.name}'),
              controller: _canvasScroll,
              primary: false,
              padding: EdgeInsets.all(inset),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: math.max(0, bounds.maxHeight - 2 * inset),
                ),
                child: Center(
                  child: Material(
                    elevation: 4,
                    shadowColor: colors.shadow.withValues(alpha: .28),
                    clipBehavior: Clip.antiAlias,
                    color: colors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: incoming.isEmpty
                            ? colors.outlineVariant
                            : colors.primary,
                      ),
                    ),
                    child: switch (area) {
                      StudioArea.home => _home(width),
                      StudioArea.sidebar =>
                        StudioLayout.mobile
                            ? _mobileNavigation(width)
                            : _sidebar(width),
                      StudioArea.card =>
                        StudioLayout.mobile
                            ? _mobileCard(width)
                            : _card(math.min(width, 338)),
                      StudioArea.player => _player(width),
                    },
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );

  Widget _piece(String id, Widget child, {bool horizontal = false}) {
    final selected = _isSelected(id);
    return _dropAt(
      id,
      _drag(
        id,
        GestureDetector(
          key: ValueKey('studio-piece-$id'),
          behavior: HitTestBehavior.opaque,
          onTap: () => _selectBlock(id),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              border: selected
                  ? Border.all(color: colors.primary, width: 2)
                  : null,
              borderRadius: BorderRadius.circular(8),
            ),
            child: child,
          ),
        ),
      ),
      horizontal: horizontal,
    );
  }

  Widget _home(double width) {
    final viewport = math.max(
      1.0,
      MediaQuery.sizeOf(context).width -
          (draft.size(StudioArea.sidebar) ?? StudioArea.sidebar.defaultSize) -
          40,
    );
    final mobileWidth = StudioLayout.mobile ? _phoneFeedWidth : viewport;
    final count = StudioLayout.mobile
        ? _previewColumns
        : DesktopFeedGeometry(
            width: viewport,
            cardWidth: size.toDouble(),
            textScaler: MediaQuery.textScalerOf(context),
            studio: draft,
          ).columns;
    final scale =
        (width / (StudioLayout.mobile ? math.max(1, mobileWidth) : viewport))
            .clamp(.35, 1.0);
    final root = _root;
    final below = items.indexOf('header') > items.indexOf('feed');
    final previewRoot = StudioLayout.mobile
        ? StudioGroup(
            horizontal: false,
            children: [
              if (!below) 'header',
              ...root.children.where((node) => node != 'header'),
              if (below) 'header',
            ],
          )
        : root;
    final group = StudioGroupView(
      group: previewRoot,
      gap: _spacing * scale,
      minColumnWidth: (StudioLayout.mobile ? 156 : 198) * scale,
      itemBuilder: (id) => _piece(
        id,
        Padding(
          padding: const EdgeInsets.all(7),
          child: _homePreview(StudioLayout.kind(id), count),
        ),
      ),
    );
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: StudioLayout.mobile && !_verticalRail
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _mobileTopBar(detached: items.contains('search')),
                  group,
                ],
              )
            : group,
      ),
    );
  }

  Widget _homePreview(String id, int count) {
    final (label, icon) = _block(id);
    final disabled = id == 'popular' && !widget.trending;
    return switch (id) {
      'feed' => _feed(count),
      'gap' => SizedBox(
        height: 20,
        child: Icon(icon, size: 16, color: colors.outline),
      ),
      'divider' => const Divider(height: 8),
      'header' when StudioLayout.mobile => _mobileChannels(),
      'header' => Row(
        children: [
          Expanded(
            child: FittedBox(
              alignment: Alignment.centerLeft,
              fit: BoxFit.scaleDown,
              child: Row(
                spacing: 14,
                children: [
                  Text(
                    '推荐',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: colors.primary,
                    ),
                  ),
                  const Text('热门'),
                  const Text('直播'),
                  const Text('分区'),
                ],
              ),
            ),
          ),
          if (!items.contains('search'))
            Icon(
              Icons.search_rounded,
              color: colors.onSurfaceVariant,
              size: 19,
            ),
        ],
      ),
      'quick' when StudioLayout.mobile => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        primary: false,
        child: Row(
          spacing: 8,
          children: [
            for (final target in const [
              'watchLater',
              'history',
              'favorites',
              'offline',
              'settings',
            ])
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: colors.secondaryContainer,
                  shape: const StadiumBorder(),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Row(
                    spacing: 4,
                    children: [
                      Icon(_blocks[target]!.$2, size: 16),
                      Text(
                        _blocks[target]!.$1,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      'quick' => Wrap(
        spacing: 14,
        runSpacing: 6,
        children: [
          for (final target in const [
            'watchLater',
            'history',
            'favorites',
            'offline',
            'settings',
          ])
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  Icon(_blocks[target]!.$2, size: 17, color: colors.primary),
                  Text(
                    _blocks[target]!.$1,
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
        ],
      ),
      'search' => Container(
        decoration: BoxDecoration(
          color: colors.surfaceContainer,
          borderRadius: BorderRadius.circular(15),
        ),
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
        child: Row(
          spacing: 6,
          children: [
            Icon(icon, size: 17),
            Expanded(
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
      'popular' => Row(
        spacing: 6,
        children: [
          Icon(
            disabled ? Icons.visibility_off_outlined : icon,
            color: disabled ? colors.outline : const Color(0xffe38747),
            size: 17,
          ),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: disabled ? colors.outline : colors.onSurface,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (!disabled)
            for (var i = 0; i < 3; i++) Expanded(child: _line(10)),
        ],
      ),
      _ => Row(
        spacing: 8,
        children: [
          Icon(icon, color: colors.primary, size: 18),
          Flexible(
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            flex: 2,
            child: LayoutBuilder(
              builder: (_, bounds) {
                final count = (bounds.maxWidth / 105).ceil().clamp(1, 4);
                return Row(
                  spacing: 6,
                  children: [
                    for (var i = 0; i < count; i++)
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (id == 'following')
                              CircleAvatar(
                                radius: 14,
                                backgroundColor: colors.secondaryContainer,
                              )
                            else
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxHeight: 42,
                                ),
                                child: _cover(i + 1),
                              ),
                            if (id == 'recent')
                              LinearProgressIndicator(
                                value: .24 + i * .17,
                                minHeight: 3,
                              ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    };
  }

  Widget _feed(int count) => Column(
    spacing: 17,
    children: [
      for (var row = 0; row < 2; row++)
        Row(
          spacing: math.min(10, 96 / count),
          children: [
            for (var col = 0; col < count; col++)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    for (final item
                        in draft.items(StudioArea.card) ??
                            StudioArea.card.platformDefaults)
                      if (item == 'cover')
                        _cover(row * count + col)
                      else
                        FractionallySizedBox(
                          widthFactor: switch (item) {
                            'title' => .90,
                            'author' => .53,
                            _ => .36,
                          },
                          child: _line(item == 'title' ? 7 : 4),
                        ),
                  ],
                ),
              ),
          ],
        ),
    ],
  );

  Widget _line(double height) => Container(
    height: height,
    decoration: BoxDecoration(
      color: colors.onSurface.withValues(alpha: .13),
      borderRadius: BorderRadius.circular(10),
    ),
  );

  Widget _sidebar(double width) => IntrinsicHeight(
    child: Row(
      children: [
        Container(
          width: math.min(size.toDouble(), width),
          color: colors.surfaceContainer,
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: _spacing.toDouble(),
            children: [
              CircleAvatar(
                backgroundColor: colors.secondaryContainer,
                child: Icon(
                  Icons.home_rounded,
                  color: colors.onSecondaryContainer,
                ),
              ),
              const Icon(Icons.dynamic_feed_rounded),
              const Spacer(),
              const SizedBox(height: 34),
              for (final id in items)
                _piece(
                  id,
                  SizedBox(
                    width: double.infinity,
                    height: switch (StudioLayout.kind(id)) {
                      'gap' => 20,
                      'divider' => 8,
                      _ => size >= 88 ? 51 : 38,
                    },
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (StudioLayout.kind(id) == 'divider')
                          const Divider(height: 8, indent: 10, endIndent: 10)
                        else
                          Icon(
                            _block(id).$2,
                            size: StudioLayout.kind(id) == 'gap' ? 15 : 21,
                          ),
                        if (size >= 88 &&
                            !{'gap', 'divider'}.contains(StudioLayout.kind(id)))
                          Text(
                            _block(id).$1,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11),
                          ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              const CircleAvatar(
                radius: 16,
                child: Icon(Icons.person_rounded, size: 18),
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 20,
              children: [
                FractionallySizedBox(widthFactor: .45, child: _line(12)),
                _feed(width > 590 ? 3 : 2),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _mobileCard(double width) {
    final template = StudioVideoTemplate.preview(draft);
    final horizontal = _horizontalCard;
    final columns = _previewColumns;
    final available = math.max(1.0, width - 20);
    final target = horizontal
        ? math.min(_phoneFeedWidth, 480.0)
        : math.max(
            1.0,
            (_phoneFeedWidth - Style.cardSpace * (columns - 1)) / columns,
          );
    Widget row(String id) => _piece(
      id,
      Text(
        switch (id) {
          'title' => '你所热爱的就是你的生活',
          'author' => 'Yuri',
          'date' => '3 小时前',
          'stats' => '▷ 32.5 万',
          _ => _block(id).$1,
        },
        maxLines: id == 'title' ? 2 : 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: id == 'title' ? colors.onSurface : colors.onSurfaceVariant,
          fontSize: id == 'title' ? size.toDouble() : 12,
          height: 1.38,
        ),
      ),
    );
    final cover = _piece(
      'cover',
      AspectRatio(
        aspectRatio: Style.aspectRatio,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: const Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: _Hills(0)),
              Positioned(
                right: 7,
                bottom: 6,
                child: Text(
                  '7:11',
                  style: TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
      horizontal: horizontal,
    );
    final fields = {
      for (final id in items)
        if (id != 'cover') id: row(id),
    };
    Widget group(List<Widget> children) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 3,
      children: children,
    );
    final Widget preview;
    if (horizontal) {
      final image = SizedBox(width: target * .38, child: cover);
      final children = template.reordered
          ? template.arrange(
              cover: image,
              fields: fields,
              gap: const SizedBox(width: 10),
              section: (rows) =>
                  Expanded(flex: rows.length, child: group(rows)),
            )
          : [
              image,
              const SizedBox(width: 10),
              Expanded(
                child: group([
                  row('title'),
                  Row(
                    spacing: 6,
                    children: [
                      Flexible(child: row('date')),
                      Flexible(child: row('author')),
                    ],
                  ),
                  row('stats'),
                ]),
              ),
            ];
      preview = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      );
    } else if (template.reordered) {
      preview = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: template.arrange(
          cover: cover,
          fields: fields,
          section: (rows) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: group(rows),
          ),
        ),
      );
    } else {
      preview = group([
        cover,
        row('title'),
        Row(
          children: [
            Expanded(child: row('stats')),
            if (StudioVideoTemplate.showInlineDate(
              target - 12,
              MediaQuery.textScalerOf(context),
            ))
              row('date'),
          ],
        ),
        row('author'),
      ]);
    }
    return SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final list in [false, true])
                IconButton(
                  key: ValueKey(list ? 'studio-card-list' : 'studio-card-grid'),
                  tooltip: list ? '横排' : '网格',
                  iconSize: 18,
                  color: list == horizontal ? colors.primary : colors.outline,
                  icon: Icon(
                    list ? Icons.view_list_outlined : Icons.grid_view_rounded,
                  ),
                  onPressed: () => _redraw(() => _horizontalCard = list),
                ),
            ],
          ),
          SizedBox(
            width: available,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(width: target, child: preview),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _card(double width) => SizedBox(
    width: width,
    child: Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 2,
        children: [
          for (final id in items)
            _piece(
              id,
              id == 'cover'
                  ? Stack(
                      children: [
                        _cover(0),
                        if (!items.contains('stats'))
                          const Positioned(
                            left: 10,
                            right: 10,
                            bottom: 8,
                            child: Row(
                              children: [
                                Icon(
                                  Icons.play_arrow_outlined,
                                  size: 16,
                                  color: Colors.white,
                                ),
                                Text(
                                  '32.5 万',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                  ),
                                ),
                                Spacer(),
                                Text(
                                  '7:11',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    )
                  : Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 5,
                      ),
                      child: Text(
                        switch (id) {
                          'title' => '你所热爱的就是你的生活',
                          'author' => 'Yuri',
                          'date' => '3 小时前',
                          'stats' => '▷ 32.5 万     7:11',
                          _ => _block(id).$1,
                        },
                        style: TextStyle(
                          color: id == 'title'
                              ? colors.onSurface
                              : colors.onSurfaceVariant,
                          fontSize: id == 'title'
                              ? size.toDouble()
                              : id == 'author'
                              ? 12.0
                              : 11.0,
                          fontWeight: id == 'title'
                              ? FontWeight.w600
                              : FontWeight.normal,
                        ),
                      ),
                    ),
            ),
        ],
      ),
    ),
  );

  Widget _player(double width) {
    final order = draft.items(StudioArea.player);
    final standard = StudioControlStrip.isStandard(order);
    final mobile = StudioLayout.mobile;
    final fullscreen = mobile && (_previewFullscreen ?? _landscape);
    final viewport = mobile ? _phoneViewport : Size.zero;
    final panelWidth = !mobile
        ? width
        : _landscape && !fullscreen
        ? MobileStudioControlStrip.landscapePanelWidth(
            viewport.width,
            viewport.height,
          )
        : viewport.width;
    final safeWidth = mobile && fullscreen && !Pref.removeSafeArea
        ? _phoneContentWidth
        : panelWidth;
    final capabilities = MobilePlayerCapabilities(
      series: _previewSeries,
      wide: fullscreen || panelWidth >= 500,
      animated: _previewExtras,
      heatmap: mobile && Pref.showDmChart,
      chapters: mobile && _previewExtras && Pref.showViewPoints,
      translation: _previewExtras,
      subtitles: _previewExtras,
    );
    Widget control(String id) => _piece(
      id,
      Tooltip(
        message: _block(id).$1,
        child: SizedBox(
          width: mobile
              ? MobileStudioControlStrip.slotWidth(id)
              : id == 'time'
              ? 83
              : 34,
          height: 34,
          child: Center(
            child: switch (id) {
              'time' => FittedBox(
                child: Text(
                  mobile ? '03:12\n07:11' : '03:12 / 07:11',
                  style: TextStyle(
                    fontSize: mobile ? 10 : 11,
                    color: Colors.white,
                  ),
                ),
              ),
              'space' => const Icon(
                Icons.more_horiz_rounded,
                color: Colors.white54,
                size: 18,
              ),
              'fullscreen' when fullscreen => const Icon(
                Icons.fullscreen_exit,
                size: 24,
                color: Colors.white,
              ),
              'speed' when mobile => const Text(
                '1.0X',
                style: TextStyle(fontSize: 13, color: Colors.white),
              ),
              _ => Icon(_block(id).$2, size: 20, color: Colors.white),
            },
          ),
        ),
      ),
      horizontal: true,
    );

    return SizedBox(
      width: width,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          _cover(0),
          Container(
            padding: const EdgeInsets.fromLTRB(10, 26, 10, 6),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0xcc10141d)],
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 5,
              children: [
                LinearProgressIndicator(
                  value: .38,
                  minHeight: 3,
                  backgroundColor: Colors.white30,
                  color: colors.primaryContainer,
                ),
                if (StudioLayout.mobile)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: math.max(1.0, safeWidth - 20),
                      child: MobileStudioControlStrip(
                        standard:
                            order == null &&
                            draft.size(area) == null &&
                            _dragSize == null,
                        order: items,
                        extent: size.toDouble(),
                        divider: items.contains('space')
                            ? control('space')
                            : null,
                        controls: {
                          for (final id in items.where(capabilities.supports))
                            if (id != 'space' &&
                                (!StudioLayout.isScript(id) ||
                                    _scripts[area]!.containsKey(id)))
                              id: control(id),
                        },
                      ),
                    ),
                  )
                else
                  StudioControlStrip(
                    order: order,
                    extent: size.toDouble(),
                    divider: items.contains('space') ? control('space') : null,
                    controls: {
                      for (final id in items)
                        if (id != 'space' &&
                            (_previewSeries ||
                                (id != 'prev' && id != 'next')) &&
                            (id != 'danmaku' ||
                                !standard ||
                                !widget.separateDanmakuBar))
                          id: control(id),
                    },
                  ),
              ],
            ),
          ),
          if (mobile)
            Positioned(
              top: 8,
              left: 8,
              child: Material(
                color: Colors.black45,
                borderRadius: BorderRadius.circular(16),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: const ValueKey('studio-player-fullscreen'),
                      tooltip: _block('fullscreen').$1,
                      color: Colors.white,
                      iconSize: 20,
                      constraints: const BoxConstraints.tightFor(
                        width: 40,
                        height: 32,
                      ),
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        fullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                      ),
                      onPressed: () =>
                          _redraw(() => _previewFullscreen = !fullscreen),
                    ),
                    IconButton(
                      key: const ValueKey('studio-player-extras'),
                      tooltip: [
                        'subtitle',
                        'aiTranslate',
                        'viewPoints',
                        'superResolution',
                      ].map((id) => _block(id).$1).join(' / '),
                      color: _previewExtras
                          ? colors.primaryContainer
                          : Colors.white,
                      iconSize: 18,
                      constraints: const BoxConstraints.tightFor(
                        width: 40,
                        height: 32,
                      ),
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        _previewExtras
                            ? Icons.closed_caption
                            : Icons.closed_caption_off_outlined,
                      ),
                      onPressed: () =>
                          _redraw(() => _previewExtras = !_previewExtras),
                    ),
                  ],
                ),
              ),
            ),
          Positioned(
            top: 8,
            right: 8,
            child: Material(
              color: Colors.black45,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                onTap: () => _redraw(() => _previewSeries = !_previewSeries),
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  child: Text(
                    _previewSeries ? '合集' : '单集',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cover(int index) => AspectRatio(
    aspectRatio: 16 / 9,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: CustomPaint(painter: _Hills(index)),
    ),
  );
}

class _Grid extends CustomPainter {
  const _Grid(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final brush = Paint()..color = color;
    for (var x = 10.0; x < size.width; x += 20) {
      for (var y = 10.0; y < size.height; y += 20) {
        canvas.drawCircle(Offset(x, y), .9, brush);
      }
    }
  }

  @override
  bool shouldRepaint(_Grid oldDelegate) => oldDelegate.color != color;
}

class _Hills extends CustomPainter {
  const _Hills(this.index);
  final int index;
  static const palettes = [
    [0xff7fa8bf, 0xffffd9ae, 0xffce8270, 0xff885977, 0xff344662],
    [0xffadc8c8, 0xffeadebd, 0xff92b0a1, 0xff5d8f87, 0xff235560],
    [0xff92a3d9, 0xfff5d4df, 0xffb8a4cf, 0xff7d75ae, 0xff454c87],
    [0xffd89764, 0xffffe7ab, 0xffdd9555, 0xffa4574d, 0xff613f49],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final palette = palettes[index % palettes.length].map(Color.new).toList();
    final rect = Offset.zero & size;
    final brush = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: palette.take(2).toList(),
      ).createShader(rect);
    canvas.drawRect(rect, brush);
    brush
      ..shader = null
      ..color = const Color(0xfffff2c8);
    final w = size.width;
    final h = size.height;
    canvas.drawCircle(
      Offset(w * (index.isEven ? .69 : .32), h * .36),
      h * .15,
      brush,
    );
    for (var layer = 0; layer < 3; layer++) {
      final path = Path()..moveTo(0, h);
      for (var step = 0; step <= 44; step++) {
        final x = step / 44;
        final phase = index * 11 + layer * 2.33;
        final y =
            .5 +
            layer * .15 +
            math.sin(x * 6 + phase) * .115 +
            math.sin(x * 14 + phase) * .05;
        path.lineTo(w * x, h * y);
      }
      path.lineTo(w, h);
      canvas.drawPath(path, brush..color = palette[layer + 2]);
    }
  }

  @override
  bool shouldRepaint(_Hills oldDelegate) => oldDelegate.index != index;
}
