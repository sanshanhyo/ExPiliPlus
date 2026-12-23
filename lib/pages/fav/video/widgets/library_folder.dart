import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/image/image_save.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/models_new/fav/fav_folder/list.dart';
import 'package:ex_piliplus/utils/bili_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';

class LibraryFolder extends StatelessWidget {
  const LibraryFolder({
    super.key,
    required this.item,
    required this.layout,
    required this.heroTag,
    required this.onTap,
  });

  final FavFolderInfo item;
  final LibraryLayout layout;
  final String heroTag;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final public = BiliUtils.isPublicFav(item.attr);
    return LibraryItem(
      layout: layout,
      onTap: onTap,
      onLongPress: item.cover.isEmpty
          ? null
          : () => imageSaveDialog(
              origin: context,
              title: item.title,
              cover: item.cover,
            ),
      title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Row(
        children: [
          Icon(
            public ? Icons.public_rounded : Icons.lock_outline_rounded,
            size: 13,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              public
                  ? context.l10n.favoritePublic
                  : context.l10n.favoritePrivate,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      detail: layout == LibraryLayout.list && item.intro?.isNotEmpty == true
          ? Text(item.intro!, maxLines: 1, overflow: TextOverflow.ellipsis)
          : null,
      cover: LibraryFolderCover(item: item, heroTag: heroTag),
    );
  }
}

class LibraryFolderCover extends StatelessWidget {
  const LibraryFolderCover({
    super.key,
    required this.item,
    required this.heroTag,
  });
  final FavFolderInfo item;
  final String heroTag;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final back in [true, false])
          Positioned(
            left: back ? 15 : 7,
            right: back ? 15 : 7,
            top: back ? 0 : 4,
            bottom: 10,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: Color.alphaBlend(
                  scheme.primary.withValues(alpha: back ? .12 : .29),
                  scheme.surfaceContainerHigh,
                ),
              ),
            ),
          ),
        Positioned.fill(
          top: 9,
          child: Hero(
            tag: heroTag,
            transitionOnUserGestures: true,
            child: LayoutBuilder(
              builder: (_, box) => item.cover.isEmpty
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.video_library_outlined,
                        color: scheme.onSurfaceVariant,
                      ),
                    )
                  : NetworkImgLayer(
                      src: item.cover,
                      width: box.maxWidth,
                      height: box.maxHeight,
                    ),
            ),
          ),
        ),
        Positioned(
          right: 6,
          bottom: 5,
          left: 6,
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: GlassSurface(
                color: Colors.black,
                level: GlassLevel.light,
                radius: 12,
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.playlist_play_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      '${item.mediaCount}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                      semanticsLabel: context.l10n.favoriteContentCount(
                        item.mediaCount,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
