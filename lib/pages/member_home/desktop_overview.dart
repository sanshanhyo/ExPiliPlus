part of 'view.dart';

// These optional sections must never hold up the main profile request.
Future<Object?> _fetchSpaceExtra(String path, int mid) async {
  try {
    final result = await Request().get(path, queryParameters: {'mid': mid});
    if (result.data['code'] == 0) {
      final Object? data = result.data['data'];
      if (path == Api.getTopVideoApi &&
          data is Map &&
          LuaContent.has('space')) {
        final owner = {'id': mid.toString()};
        final items = await LuaContent.process(
          [data],
          source: 'space',
          allowSort: false,
          describe: (item) => {
            'type': 'video',
            'id': item['bvid'],
            'bvid': item['bvid'],
            'cid': item['cid'],
            'title': item['title'],
            'publishedAt': item['pubdate'],
            'createdAt': item['ctime'],
            'owner': owner,
            'author': owner,
            'duration': item['duration'],
            'isPinned': true,
          },
        );
        if (items.isEmpty) return null;
      }
      return data;
    }
  } catch (_) {
    // Private spaces and unauthenticated requests may omit this section.
  }
  return null;
}

extension _DesktopOverview on _MemberHomeState {
  Widget _overview(SpaceData data, List<Widget> sections) {
    final side = SliverToBoxAdapter(child: _details(data));
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        if (constraints.crossAxisExtent < 850 || sections.length == 1) {
          return SliverMainAxisGroup(slivers: [...sections, side]);
        }
        return SliverCrossAxisGroup(
          slivers: [
            SliverCrossAxisExpanded(
              flex: 3,
              sliver: SliverMainAxisGroup(slivers: sections),
            ),
            SliverCrossAxisExpanded(flex: 1, sliver: side),
          ],
        );
      },
    );
  }

  Widget get _featured => SliverToBoxAdapter(
    child: FutureBuilder<Object?>(
      future: _topVideo,
      builder: (context, snapshot) {
        if (snapshot.data
            case {
              'title': final String title,
              'pic': final String image,
              'bvid': final String bvid,
              'cid': final int cid,
            }
            when bvid.isNotEmpty && cid > 0) {
          final description = (snapshot.data as Map)['desc'];
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
            child: Material(
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              color: colorScheme.surfaceContainerLow,
              child: InkWell(
                onTap: () => PageUtils.toVideoPage(
                  bvid: bvid,
                  cid: cid,
                  cover: image,
                  title: title,
                ),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final width = (box.maxWidth * .42).clamp(0.0, 360.0);
                    return Row(
                      children: [
                        NetworkImgLayer(
                          src: image,
                          width: width,
                          height: width * 9 / 16,
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.l10n.commonPin,
                                  style: TextStyle(
                                    color: colorScheme.primary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (LuaContent.badge(snapshot.data) != null)
                                  LuaContentBadge(item: snapshot.data!),
                                const SizedBox(height: 6),
                                Text(
                                  title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (description is String &&
                                    description.trim().isNotEmpty &&
                                    width > 230) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    description,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          );
        }
        return const SizedBox.shrink();
      },
    ),
  );

  Widget _details(SpaceData data) {
    final card = data.card;
    final live = data.live;
    final verify = card?.officialVerify?.desc;
    final series = [...?data.ugcSeason?.item, ...?data.series?.item]
        .where(
          (item) =>
              item.title?.isNotEmpty == true && item.uri?.isNotEmpty == true,
        )
        .take(4);
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 18, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (live != null && live.roomStatus == 1 && (live.roomid ?? 0) > 0)
            _block(
              Icons.live_tv_rounded,
              live.liveStatus == 1 ? l10n.liveNow : l10n.commonLiveRooms,
              [
                if (live.title?.isNotEmpty == true)
                  Text(
                    live.title!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
              onTap: () => PageUtils.toLiveRoom(live.roomid),
            ),
          FutureBuilder<Object?>(
            future: _notice,
            builder: (context, snapshot) {
              if (snapshot.data case final String notice
                  when notice.trim().isNotEmpty) {
                return _block(Icons.campaign_outlined, null, [
                  SelectableText(notice.trim()),
                ]);
              }
              return const SizedBox.shrink();
            },
          ),
          _block(Icons.badge_outlined, l10n.profileTitle, [
            if (verify != null && verify.isNotEmpty) Text(verify),
            SelectableText('UID  ${_ctr.mid}'),
            for (final tag in card?.spaceTag ?? const [])
              if (tag.title?.isNotEmpty == true) Text(tag.title!),
          ]),
          if (series.isNotEmpty)
            _block(Icons.video_library_outlined, l10n.videoCollectionLabel, [
              for (final item in series)
                InkWell(
                  onTap: () => PiliScheme.routePushFromUrl(item.uri!),
                  child: Row(
                    children: [
                      if (item.cover?.isNotEmpty == true) ...[
                        NetworkImgLayer(src: item.cover, width: 64, height: 40),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          item.title!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ]),
        ],
      ),
    );
  }

  Widget _block(
    IconData icon,
    String? title,
    List<Widget> children, {
    VoidCallback? onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: .36),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: DefaultTextStyle.merge(
              style: TextStyle(
                color: colorScheme.onSurfaceVariant,
                fontSize: 13,
                height: 1.5,
              ),
              child: Column(
                spacing: 10,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, size: 19, color: colorScheme.primary),
                      const SizedBox(width: 8),
                      if (title != null)
                        Expanded(
                          child: Text(
                            title,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onSurface,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      if (onTap != null)
                        const Icon(Icons.chevron_right_rounded, size: 18),
                    ],
                  ),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
