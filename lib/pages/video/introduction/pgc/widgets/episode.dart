import 'package:ex_piliplus/utils/extension/l10n_ext.dart';

import 'dart:async' show StreamSubscription;

import 'package:ex_piliplus/common/assets.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/episode.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/new_ep.dart';
import 'package:ex_piliplus/models_new/video/video_detail/episode.dart'
    hide EpisodeItem;
import 'package:ex_piliplus/pages/video/introduction/pgc/controller.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/num_ext.dart';
import 'package:ex_piliplus/utils/extension/theme_ext.dart';
import 'package:ex_piliplus/utils/scroll_offset_helper.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_svg/svg.dart';
import 'package:material_ui/material_ui.dart';

class EpisodePanel extends StatefulWidget {
  const EpisodePanel({
    super.key,
    required this.pgcController,
    required this.showEpisodes,
    required this.onChangeEpisode,
  });

  final ShowEpisodes showEpisodes;
  final PgcIntroController pgcController;
  final OnChangePgcEpisode onChangeEpisode;

  @override
  State<EpisodePanel> createState() => _EpisodePanelState();
}

class _EpisodePanelState extends State<EpisodePanel> {
  int? _seasonId;
  int get _index => _pgcController.episodeIndex;
  bool get _isEpisode => _pgcController.episodeType == .episode;

  late NewEp? _newEp;
  late List<EpisodeItem> _episodes;
  late final isPugv = _episodes.first.from == 'pugv';

  late final _pgcController = widget.pgcController;
  late final _videoDetailCtr = _pgcController.videoDetailCtr;
  late final StreamSubscription<int> _listener;
  late final ScrollController _scrollController;

  late final bool _isVip;
  late ColorScheme colorScheme;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    colorScheme = .of(context);
  }

  @override
  void didUpdateWidget(EpisodePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _initIfNeeded();
  }

  @override
  void dispose() {
    _listener.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _initIfNeeded();
    _isVip = Accounts.isVideoVip;

    _scrollController = ScrollController(keepScrollOffset: false);
    _listener = _videoDetailCtr.cid.listen(_onCidChanged);
    if (_index > 0) {
      WidgetsBinding.instance.addPostFrameCallback(_jumpToCurrent);
    }
  }

  void _jumpToCurrent([_, bool anim = false]) {
    final position = _scrollController.position;
    final scrollOffset = calcPageItemOffset(
      index: _index,
      itemCount: _episodes.length,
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

  (bool seasonChanged, bool dispose) _initIfNeeded() {
    if (_seasonId == _pgcController.seasonId) return const (false, false);
    final item = _pgcController.pgcItem;
    if (!item.hasEpisodes) return const (true, true);
    _seasonId = _pgcController.seasonId;
    _episodes = item.episodes!;
    _newEp = item.newEp;
    return const (true, false);
  }

  void _onCidChanged(int cid) {
    final (bool seasonChanged, bool dispose) = _initIfNeeded();
    if (dispose || !mounted) return;
    setState(() {});
    if (seasonChanged) {
      _jumpToCurrent();
    } else if (_isEpisode) {
      _jumpToCurrent(null, true);
    }
  }

  Widget _currEpisodeTitle() {
    final currEpisode = _episodes[_index];
    return Text(
      context.l10n.playerNowPlayingTitle(
        currEpisode.longTitle ?? currEpisode.title ?? '',
      ),
      overflow: .ellipsis,
      style: TextStyle(fontSize: 12, color: colorScheme.outline),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const .only(top: 5, bottom: 3),
          child: Row(
            mainAxisAlignment: .spaceBetween,
            children: [
              Text(context.l10n.videoCollectionLabel),
              if (_isEpisode && _index != -1)
                Expanded(child: _currEpisodeTitle()),
              const SizedBox(width: 10),
              SizedBox(
                height: 34,
                child: TextButton(
                  style: const ButtonStyle(
                    padding: WidgetStatePropertyAll(.zero),
                  ),
                  onPressed: () =>
                      widget.showEpisodes(type: .pgc, episodeType: .episode),
                  child: Text(
                    _newEp?.desc?.contains('连载') == true
                        ? context.l10n.videoOngoingUpdatedTo(
                            Utils.isStringNumeric(_newEp!.title!)
                                ? context.l10n.videoEpisodeLabel(_newEp!.title!)
                                : _newEp!.title!,
                          )
                        : _newEp?.desc ?? context.l10n.commonViewAll,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 60,
          child: ListView.builder(
            padding: .zero,
            itemExtent: kPageItemExtent,
            scrollDirection: .horizontal,
            controller: _scrollController,
            itemCount: _episodes.length,
            physics: const AlwaysScrollableScrollPhysics(),
            itemBuilder: (context, index) => _buildItem(index),
          ),
        ),
      ],
    );
  }

  Widget _buildItem(int index) {
    final item = _episodes[index];
    final isCurr = index == _index;
    final hasLongTitle = item.longTitle?.isNotEmpty == true;
    final color = isCurr ? colorScheme.primary : colorScheme.onSurface;
    return Container(
      width: kPageItemExtent,
      height: 60,
      margin: index != _episodes.length - 1 ? const .only(right: 10) : null,
      child: Material(
        color: colorScheme.onInverseSurface,
        borderRadius: const .all(.circular(6)),
        child: InkWell(
          borderRadius: const .all(.circular(6)),
          onTap: () {
            if (isCurr) return;
            if (item.badge == '会员' && !_isVip) {
              SmartDialog.showToast(context.l10n.videoPremiumRequired);
            }
            widget.onChangeEpisode(item, episodeType: .episode);
          },
          child: Padding(
            padding: const .symmetric(vertical: 8, horizontal: 10),
            child: Column(
              spacing: 3,
              crossAxisAlignment: .start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        maxLines: hasLongTitle ? 1 : 2,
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
                                    semanticLabel:
                                        context.l10n.playerNowPlaying,
                                  ),
                                ),
                              ),
                            TextSpan(
                              text:
                                  item.title ??
                                  context.l10n.videoEpisodeNumber(index + 1),
                              style: TextStyle(
                                fontSize: 13,
                                color: color,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (item.badge?.isNotEmpty == true) ...[
                      const SizedBox(width: 2),
                      if (item.badge == '会员')
                        SvgPicture.asset(
                          Assets.vipIcon,
                          height: 16,
                          semanticsLabel: context.l10n.accountPremium,
                        )
                      else
                        Text(
                          item.badge!,
                          style: TextStyle(
                            fontSize: 11,
                            color: switch (item.badge) {
                              '限免' => colorScheme.freeColor,
                              '预告' => colorScheme.onSurfaceVariant,
                              _ => colorScheme.primary,
                            },
                          ),
                        ),
                    ],
                  ],
                ),
                if (hasLongTitle)
                  Text(
                    isPugv ? item.title! : item.longTitle!,
                    maxLines: 1,
                    overflow: .ellipsis,
                    style: TextStyle(fontSize: 13, color: color),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
