import 'package:ex_piliplus/common/widgets/badge.dart';
import 'package:ex_piliplus/common/widgets/image/image_save.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/models/search/result.dart';
import 'package:ex_piliplus/utils/app_scheme.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

class SearchActivityItem extends StatelessWidget {
  const SearchActivityItem({
    super.key,
    required this.item,
    this.mobile = false,
  });

  final SearchActivity item;
  final bool mobile;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    void onLongPress() => imageSaveDialog(title: item.title, cover: item.cover);
    return Material(
      type: .transparency,
      child: Column(
        children: [
          InkWell(
            onTap: () => PiliScheme.routePushFromUrl(item.url),
            onLongPress: PlatformUtils.isMobile ? onLongPress : null,
            onSecondaryTap: PlatformUtils.isDesktop ? onLongPress : null,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 12,
                vertical: mobile ? 12 : 5,
              ),
              child: Row(
                spacing: 10,
                crossAxisAlignment: mobile
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
                children: [
                  if (mobile)
                    Flexible(
                      flex: 4,
                      child: AspectRatio(
                        aspectRatio: 1.6,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            LayoutBuilder(
                              builder: (_, box) => NetworkImgLayer(
                                src: item.cover,
                                width: box.maxWidth,
                                height: box.maxHeight,
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            if (item.status == 1)
                              PBadge(
                                text: context.l10n.liveNow,
                                top: 5,
                                right: 5,
                                size: .small,
                              ),
                          ],
                        ),
                      ),
                    )
                  else
                    Stack(
                      clipBehavior: .none,
                      children: [
                        NetworkImgLayer(
                          src: item.cover,
                          width: 160,
                          height: 100,
                        ),
                        if (item.status == 1)
                          const PBadge(text: '直播', top: 6.0, right: 6.0),
                      ],
                    ),
                  Expanded(
                    flex: mobile ? 5 : 1,
                    child: Column(
                      spacing: 4,
                      crossAxisAlignment: .start,
                      children: [
                        Text(
                          item.title ?? '',
                          maxLines: mobile ? 2 : null,
                          overflow: mobile ? TextOverflow.ellipsis : null,
                          style: mobile
                              ? Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w600)
                              : null,
                        ),
                        if (item.desc != null)
                          Text(
                            item.desc!,
                            maxLines: mobile ? 2 : null,
                            overflow: mobile ? TextOverflow.ellipsis : null,
                            style: TextStyle(
                              fontSize: 12,
                              color: colorScheme.outline,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!mobile)
            Divider(
              height: 14,
              color: colorScheme.outline.withValues(alpha: 0.1),
            ),
        ],
      ),
    );
  }
}
