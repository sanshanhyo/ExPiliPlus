import 'package:ex_piliplus/pages/video/introduction/ugc/widgets/mobile_episode_rail.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/common/assets.dart';
import 'package:ex_piliplus/models_new/video/video_detail/episode.dart';
import 'package:ex_piliplus/models_new/video/video_detail/page.dart';
import 'package:ex_piliplus/pages/video/introduction/ugc/controller.dart';
import 'package:ex_piliplus/utils/extension/num_ext.dart';
import 'package:ex_piliplus/utils/scroll_offset_helper.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:material_ui/material_ui.dart';

class PagePanel extends StatefulWidget {
  const PagePanel({
    super.key,
    this.mobileGlass = false,
    this.parts,
    this.bvid,
    this.cover,

    this.cidSet,
    this.onDownload,

    this.onBack,
    this.showList = true,

    this.showEpisodes,
    required this.ugcIntroController,
  });

  final String? bvid;
  final String? cover;
  final List<Part>? parts;

  final Set<int>? cidSet;
  final bool Function(Part part)? onDownload;

  final bool showList; // ugc side panel
  final VoidCallback? onBack; // episode panel

  final bool mobileGlass;
  final ShowEpisodes? showEpisodes;
  final UgcIntroController ugcIntroController;

  @override
  State<PagePanel> createState() => _PagePanelState();
}

class _PagePanelState extends State<PagePanel> {
  String? _bvid;
  late List<Part> _parts;
  late bool _isCurr;
  int get _index => _ugcController.partIndex;

  late ColorScheme colorScheme;
  late final ScrollController _scrollController;
  late final _ugcController = widget.ugcIntroController;
  late final _videoDetailCtr = _ugcController.videoDetailCtr;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    colorScheme = .of(context);
  }

  @override
  void didUpdateWidget(PagePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.parts != oldWidget.parts) {
      _reset();
    }
  }

  @override
  void dispose() {
    _ugcController.indexNotifier.removeListener(_listener);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _reset();
    _scrollController = ScrollController(keepScrollOffset: false);
    if (!widget.mobileGlass && _isCurr && _index > 0) {
      WidgetsBinding.instance.addPostFrameCallback(_jumpToCurrent);
    }
  }

  void _jumpToCurrent([_, bool anim = false]) {
    if (!mounted || !_scrollController.hasClients) return;
    final position = _scrollController.position;
    final scrollOffset = calcPageItemOffset(
      index: _index,
      itemCount: _parts.length,
      viewportDimension: position.viewportDimension,
    );
    if (anim) {
      position.animateTo(
        scrollOffset,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );
    } else {
      position.jumpTo(scrollOffset);
    }
  }

  void _reset() {
    if (_isCurr = widget.parts == null) {
      _initIfNeeded();
      _ugcController.indexNotifier.addListener(_listener);
    } else {
      _ugcController.indexNotifier.removeListener(_listener);
      _parts = widget.parts!;
    }
  }

  (bool bvidChanged, bool dispose) _initIfNeeded() {
    assert(_isCurr);
    final videoDetail = _ugcController.videoDetail.rawValue;
    if (!videoDetail.hasParts) return const (true, true);
    final bvidChanged = _bvid != _videoDetailCtr.bvid;
    _bvid = _videoDetailCtr.bvid;
    _parts = videoDetail.pages!;
    return (bvidChanged, false);
  }

  void _listener() {
    final (bool bvidChanged, bool dispose) = _initIfNeeded();
    if (dispose) return;
    if (!mounted) return;
    setState(() {});
    if (widget.mobileGlass) return;
    if (bvidChanged) {
      _jumpToCurrent();
    } else {
      _jumpToCurrent(null, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.mobileGlass && widget.showEpisodes != null) {
      return MobileEpisodeRail(
        title: context.l10n.videoEpisodes,
        current: _index,
        episodes: _parts,
        onOpen: () => widget.showEpisodes!(type: .part),
        onSelect: _selectPart,
        progress: mobileEpisodeProgress(_ugcController),
      );
    }
    final child = widget.showList
        ? SizedBox(
            height: 45,
            child: ListView.builder(
              padding: .zero,
              itemExtent: kPageItemExtent,
              itemCount: _parts.length,
              scrollDirection: .horizontal,
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              itemBuilder: (context, index) => _buildItem(index),
            ),
          )
        : null;

    if (widget.showEpisodes != null) {
      final header = Padding(
        padding: const .only(top: 8, bottom: 2),
        child: Row(
          mainAxisAlignment: .spaceBetween,
          children: [
            Text(context.l10n.videoEpisodes),
            Expanded(
              child: Text(
                context.l10n.playerNowPlayingTitle(_parts[_index].part ?? ''),
                overflow: .ellipsis,
                style: TextStyle(fontSize: 12, color: colorScheme.outline),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              height: 34,
              child: TextButton(
                style: const ButtonStyle(
                  padding: WidgetStatePropertyAll(.zero),
                ),
                onPressed: () => widget.showEpisodes!(type: .part),
                child: Text(
                  context.l10n.videoEpisodeCount(_parts.length),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ),
          ],
        ),
      );
      if (widget.showList) {
        return Column(children: [header, child!]);
      }
      return header;
    }

    return child!;
  }

  void _selectPart(int index) {
    final item = _parts[index];
    if (widget.onDownload case final onDownload?) {
      if (onDownload(item) && mounted) setState(() {});
      return;
    }
    widget.onBack?.call();
    if (_isCurr && _index == index) return;
    _ugcController.onChangeEpisode(
      item
        ..bvid ??= widget.bvid
        ..cover ??= widget.cover,
    );
  }

  Widget _buildItem(int index) {
    final isCurr = _isCurr && _index == index;
    final item = _parts[index];
    return Container(
      width: kPageItemExtent,
      margin: index != _parts.length - 1 ? const .only(right: 10) : null,
      child: Material(
        color: colorScheme.onInverseSurface,
        borderRadius: const .all(.circular(6)),
        child: InkWell(
          borderRadius: const .all(.circular(6)),
          onTap: () => _selectPart(index),
          child: Stack(
            clipBehavior: .none,
            children: [
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const .symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: colorScheme.secondaryContainer.withValues(
                      alpha: .7,
                    ),
                    borderRadius: const .only(
                      topLeft: .circular(2),
                      bottomRight: .circular(6),
                    ),
                  ),
                  child: Text(
                    (index + 1).toString(),
                    style: TextStyle(
                      fontSize: 10.5,
                      color: colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const .symmetric(horizontal: 8),
                child: Align(
                  alignment: .centerLeft,
                  child: Text.rich(
                    maxLines: 2,
                    overflow: .ellipsis,
                    style: TextStyle(
                      height: 1.1,
                      fontSize: 13,
                      color: isCurr
                          ? colorScheme.primary
                          : colorScheme.onSurface,
                    ),
                    strutStyle: const .new(height: 1.1, fontSize: 13),
                    TextSpan(
                      children: [
                        if (isCurr)
                          WidgetSpan(
                            alignment: .middle,
                            child: Padding(
                              padding: const .only(right: 6),
                              child: Image.asset(
                                Assets.livingStatic,
                                color: colorScheme.primary,
                                height: 12,
                                cacheHeight: 12.cacheSize(context),
                                semanticLabel: context.l10n.playerNowPlaying,
                              ),
                            ),
                          )
                        else if (widget.cidSet?.contains(item.cid) ?? false)
                          WidgetSpan(
                            alignment: .middle,
                            child: Icon(
                              size: 13,
                              color: colorScheme.secondary.withValues(
                                alpha: .8,
                              ),
                              FontAwesomeIcons.circleDown,
                            ),
                          ),
                        TextSpan(text: item.part),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
