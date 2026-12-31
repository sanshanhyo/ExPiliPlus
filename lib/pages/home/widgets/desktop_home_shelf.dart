import 'package:yuri/services/lua/lua_discovery.dart';
import 'package:yuri/pages/studio/studio_layout.dart';
import 'package:yuri/pages/main/widgets/mobile_studio_navigation.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuri/common/widgets/desktop_side_panel.dart';
import 'package:yuri/common/widgets/image/network_img_layer.dart';
import 'package:yuri/common/widgets/video_card/video_card_h.dart'
    show pushVideoH;
import 'package:yuri/http/dynamics.dart';
import 'package:yuri/http/fav.dart';
import 'package:yuri/http/live.dart';
import 'package:yuri/http/user.dart';
import 'package:yuri/http/video.dart';
import 'package:yuri/pages/fav_detail/view.dart';
import 'package:yuri/pages/home/widgets/desktop_home_navigation.dart';
import 'package:yuri/pages/later/widgets/video_card_h_later.dart'
    show onPushLater;
import 'package:yuri/pages/main/controller.dart';
import 'package:yuri/pages/main/widgets/desktop_account_menu_actions.dart';
import 'package:yuri/utils/accounts.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/page_utils.dart';
import 'package:yuri/utils/storage_pref.dart';

/// Shelves only fetch when mounted by the user's active home layout.
class DesktopHomeShelf extends StatelessWidget {
  const DesktopHomeShelf({super.key, required this.kind});
  final String kind;
  static const kinds = {
    'watchLater',
    'favorites',
    'following',
    'live',
    'ranking',
    'bangumi',
    'dynamics',
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      Accounts.mainRevision,
      Accounts.recommendRevision,
    ]),
    builder: (context, _) => _AccountShelf(
      key: ValueKey((
        kind,
        Accounts.mainRevision.value,
        Accounts.recommendRevision.value,
      )),
      kind: kind,
    ),
  );
}

class _AccountShelf extends StatefulWidget {
  const _AccountShelf({required super.key, required this.kind});
  final String kind;

  @override
  State<_AccountShelf> createState() => _AccountShelfState();
}

class _Entry {
  const _Entry({
    required this.label,
    required this.cover,
    required this.open,
    this.folderId,
  });
  final String label;
  final String? cover;
  final VoidCallback open;
  final int? folderId;
}

class _AccountShelfState extends State<_AccountShelf> {
  // Duplicate shelves can share in-flight work, but never account data or a
  // BuildContext. Results leave the map as soon as the request completes.
  static final _loading = <(String, int, int), Future<List<_Entry>>>{};
  late final Future<List<_Entry>> _items = _request();
  _Entry? _folder;
  Future<List<_Entry>>? _folderItems;

  void _previewFolder(_Entry? folder) {
    setState(() {
      _folder = folder;
      _folderItems = folder == null ? null : _folderVideos(folder.folderId!);
    });
  }

  Future<List<_Entry>> _folderVideos(int id) async {
    final result = (await LuaDiscovery.display(
      FavHttp.userFavFolderDetail(
        mediaId: id,
        pn: 1,
        ps: 20,
      ),
      'favorites',
    )).dataOrNull?.medias;
    if (result == null) return [];
    return [
      for (final video in result)
        if (!const [1, 9].contains(video.attr) &&
            video.bvid?.isNotEmpty == true &&
            video.ugc?.firstCid != null)
          _Entry(
            label: video.title ?? '',
            cover: video.cover,
            open: () => PageUtils.toVideoPage(
              bvid: video.bvid,
              cid: video.ugc!.firstCid!,
              cover: video.cover,
              title: video.title,
            ),
          )
        else if (video.type == 24 && video.ogv?.seasonId != null)
          _Entry(
            label: video.title ?? '',
            cover: video.cover,
            open: () => PageUtils.viewPgc(
              seasonId: video.ogv!.seasonId,
              epId: video.id,
            ),
          ),
    ];
  }

  Future<List<_Entry>> _request() {
    final key = (
      widget.kind,
      Accounts.mainRevision.value,
      Accounts.recommendRevision.value,
    );
    return _loading.putIfAbsent(
      key,
      () => _load(widget.kind).whenComplete(() {
        _loading.remove(key);
      }),
    );
  }

  static Future<List<_Entry>> _load(String kind) async {
    final user = Accounts.main;
    if (!user.isLogin && kind != 'live' && kind != 'ranking') return [];
    switch (kind) {
      case 'watchLater':
        final items = (await LuaDiscovery.display(
          UserHttp.seeYouLater(
            page: 1,
            ps: 12,
          ),
          'watchLater',
        )).dataOrNull?.list;
        if (items == null) return [];
        return [
          for (final item in items)
            _Entry(
              label: item.title ?? '',
              cover: item.pic,
              open: () => onPushLater(item),
            ),
        ];
      case 'favorites':
        final items = (await FavHttp.userfavFolder(
          pn: 1,
          ps: 20,
          mid: user.mid,
        )).dataOrNull?.list;
        if (items == null) return [];
        return [
          for (final folder in items)
            _Entry(
              label: folder.title,
              folderId: folder.id,
              cover: folder.cover,
              open: () {
                final context = Get.context;
                if (context == null || !identical(user, Accounts.main)) return;
                if (StudioLayout.mobile) {
                  Get.toNamed(
                    '/favDetail',
                    arguments: folder,
                    parameters: {
                      'mediaId': folder.id.toString(),
                      'heroTag': 'home-fav-${folder.id}',
                    },
                  );
                  return;
                }
                showDesktopSidePanel(
                  context,
                  routeName: '/favDetailPanel',
                  halfWidth: true,
                  builder: (_) => FavDetailPage(
                    mediaId: folder.id,
                    heroTag: 'home-fav-${folder.id}',
                  ),
                );
              },
            ),
        ];
      case 'following':
        final items = (await LuaDiscovery.display(
          UserHttp.followedUp(
            mid: user.mid,
            pn: 1,
          ),
          'following',
        )).dataOrNull?.list;
        if (items == null) return [];
        return [
          for (final item in items)
            if (item.mid > 0)
              _Entry(
                label: item.uname ?? '',
                cover: item.face,
                open: () =>
                    Get.toNamed('/member', parameters: {'mid': '${item.mid}'}),
              ),
        ];
      case 'live':
        final items = (await LuaDiscovery.display(
          LiveHttp.liveFeedIndex(pn: 1),
          'live',
        )).dataOrNull?.cardList;
        if (items == null) return [];
        return [
          for (final card in items)
            if (card.cardData?.smallCardV1 case final room?
                when room.roomid != null)
              _Entry(
                label: room.title ?? room.uname ?? '',
                cover: room.systemCover,
                open: () => PageUtils.toLiveRoom(room.roomid),
              ),
        ];
      case 'ranking':
        final items = (await VideoHttp.getRankVideoList(0)).dataOrNull;
        if (items == null) return [];
        return [
          for (final video in items.take(12))
            _Entry(
              label: video.title,
              cover: video.cover,
              open: () => pushVideoH(video),
            ),
        ];
      case 'bangumi':
        final items = (await FavHttp.favPgc(type: 1, pn: 1)).dataOrNull?.list;
        if (items == null) return [];
        return [
          for (final item in items)
            if (item.seasonId != null)
              _Entry(
                label: item.title ?? '',
                cover: item.cover,
                open: () => PageUtils.browsePgc(seasonId: item.seasonId),
              ),
        ];
      case 'dynamics':
        final items = (await LuaDiscovery.display(
          DynamicsHttp.followDynamic(
            skipFilteredPages: false,
            bannedMids: Pref.enablePermanentDynamicBlock
                ? Pref.dynamicBannedMids
                : null,
          ),
          'dynamics',
        )).dataOrNull?.items;
        if (items == null) return [];
        return [
          for (final item in items.take(12))
            _Entry(
              label:
                  item.modules.moduleDynamic?.major?.archive?.title ??
                  item.modules.moduleDynamic?.desc?.text ??
                  item.modules.moduleDynamic?.major?.opus?.title ??
                  item.modules.moduleAuthor?.name ??
                  '',
              cover: item.modules.moduleAuthor?.face,
              open: () => PageUtils.pushDynDetail(item),
            ),
        ];
      default:
        return [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (title, icon) = switch (widget.kind) {
      'watchLater' => (l10n.mineWatchLater, Icons.watch_later_outlined),
      'favorites' => (l10n.memberTabFavorites, Icons.star_border_rounded),
      'following' => (l10n.mineFollowing, Icons.people_outline),
      'live' => (l10n.navigationLive, Icons.live_tv_outlined),
      'ranking' => (l10n.homeRankings, Icons.leaderboard_outlined),
      'bangumi' => (l10n.navigationAnime, Icons.movie_outlined),
      _ => (l10n.navigationFeed, Icons.dynamic_feed_outlined),
    };
    return SizedBox(
      height: 66,
      child: FutureBuilder(
        key: ValueKey(_folder?.folderId),
        future: _folderItems ?? _items,
        builder: (context, snapshot) {
          final items = snapshot.data ?? const <_Entry>[];
          return ListView.separated(
            primary: false,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            scrollDirection: Axis.horizontal,
            itemCount: items.length + 1,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              if (index == 0) {
                if (_folder case final folder?) {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: l10n.commonBack,
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        onPressed: () => _previewFolder(null),
                      ),
                      TextButton(
                        onPressed: folder.open,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 132),
                          child: Text(
                            folder.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  );
                }
                return Center(
                  child: TextButton.icon(
                    icon: Icon(icon, size: 18),
                    label: Text(title),
                    onPressed: () => _open(context),
                  ),
                );
              }
              final item = items[index - 1];
              final avatar =
                  widget.kind == 'following' || widget.kind == 'dynamics';
              return Center(
                child: Material(
                  color: ColorScheme.of(context).surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: item.open,
                    child: SizedBox(
                      width: widget.kind == 'following' ? 140 : 228,
                      height: 50,
                      child: Row(
                        children: [
                          if (avatar) const SizedBox(width: 8),
                          NetworkImgLayer(
                            src: item.cover,
                            type: avatar ? .avatar : .def,
                            width: avatar ? 34 : 88,
                            height: avatar ? 34 : 50,
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              child: Text(
                                item.label,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelLarge,
                              ),
                            ),
                          ),
                          if (item.folderId != null)
                            IconButton(
                              icon: const Icon(
                                Icons.preview_outlined,
                                size: 18,
                              ),
                              tooltip: l10n.commonPreview,
                              onPressed: () => _previewFolder(item),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  void _open(BuildContext context) {
    if (StudioLayout.mobile &&
        const {'watchLater', 'favorites'}.contains(widget.kind)) {
      openMobileShortcut(widget.kind);
      return;
    }
    switch (widget.kind) {
      case 'watchLater':
        DesktopAccountMenuActions.invoke(context, .watchLater);
      case 'favorites':
        DesktopAccountMenuActions.invoke(context, .favorites);
      case 'following':
        openDesktopFollowing(context);
      case 'live':
        openDesktopHomeTab(context, .live);
      case 'ranking':
        openDesktopHomeTab(context, .rank);
      case 'bangumi':
        openDesktopHomeTab(context, .bangumi);
      case 'dynamics':
        final main = Get.find<MainController>();
        final index = main.navigationBars.indexOf(.dynamics);
        if (index >= 0) {
          main.setIndex(index);
        } else {
          Get.toNamed('/dynamics');
        }
    }
  }
}
