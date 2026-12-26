import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/common/style.dart';
import 'package:ex_piliplus/common/widgets/image/image_save.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/stat/stat.dart';
import 'package:ex_piliplus/grpc/bilibili/app/listener/v1.pbenum.dart'
    show PlaylistSource;
import 'package:ex_piliplus/models/common/stat_type.dart';
import 'package:ex_piliplus/models_new/space/space_audio/item.dart';
import 'package:ex_piliplus/pages/audio/view.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

class MemberAudioItem extends StatelessWidget {
  const MemberAudioItem(this.item, {super.key, this.layout, this.coverHeroTag});
  final LibraryLayout? layout;
  final String? coverHeroTag;

  final SpaceAudioItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasStat = item.statistic != null;
    void onLongPress() => imageSaveDialog(title: item.title, cover: item.cover);
    if (layout case final mode?) {
      final tag = coverHeroTag;
      final source = item.cover;
      final hasArt = source?.isNotEmpty == true;
      final art = LayoutBuilder(
        builder: (_, box) => hasArt
            ? NetworkImgLayer(
                src: source,
                width: box.maxWidth,
                height: box.maxHeight,
              )
            : DecoratedBox(
                decoration: BoxDecoration(
                  color: theme.colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.music_note_rounded),
              ),
      );
      final timestamp = item.ctime;
      final date = timestamp == null
          ? null
          : DateFormatUtils.dateFormat(
              hasStat ? timestamp ~/ 1000 : timestamp,
              localizations: context.l10n,
            );
      final stats = item.statistic;
      return LibraryItem(
        layout: mode,
        coverAspectRatio: 1,
        cover: tag == null || !hasArt
            ? art
            : Hero(tag: tag, transitionOnUserGestures: true, child: art),
        title: Text(item.title ?? ''),
        subtitle: date == null ? null : Text(date),
        detail: stats == null || mode == LibraryLayout.compact
            ? null
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.headphones_rounded, size: 14),
                    const SizedBox(width: 4),
                    Text(NumUtils.numFormat(stats.play)),
                    const SizedBox(width: 12),
                    const Icon(Icons.chat_bubble_outline_rounded, size: 13),
                    const SizedBox(width: 4),
                    Text(NumUtils.numFormat(stats.comment)),
                  ],
                ),
              ),
        onLongPress: hasArt ? onLongPress : null,
        onTap: item.id == null || item.uid == null
            ? null
            : () => AudioPage.toAudioPage(
                itemType: 3,
                id: item.uid,
                oid: item.id!,
                from: PlaylistSource.MEM_SPACE,
                coverHeroTag: hasArt ? tag : null,
                initialCover: source,
              ),
      );
    }
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => AudioPage.toAudioPage(
          itemType: 3,
          id: item.uid!,
          oid: item.id!,
          from: PlaylistSource.MEM_SPACE,
        ),
        onLongPress: onLongPress,
        onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Style.safeSpace,
            vertical: 5,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: LayoutBuilder(
                  builder:
                      (BuildContext context, BoxConstraints boxConstraints) {
                        return NetworkImgLayer(
                          src: item.cover,
                          width: boxConstraints.maxWidth,
                          height: boxConstraints.maxHeight,
                          borderRadius: const BorderRadius.all(
                            Radius.circular(4),
                          ),
                        );
                      },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      DateFormatUtils.dateFormat(
                        hasStat ? item.ctime! ~/ 1000 : item.ctime!,
                      ),
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (hasStat)
                      Row(
                        spacing: 16,
                        children: [
                          StatWidget(
                            type: StatType.listen,
                            value: item.statistic!.play,
                          ),
                          StatWidget(
                            type: StatType.reply,
                            value: item.statistic!.comment,
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
