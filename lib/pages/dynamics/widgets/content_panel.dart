import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
// 内容
import 'package:ex_piliplus/common/widgets/custom_icon.dart';
import 'package:ex_piliplus/common/widgets/text_more/text_more.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/image_grid/image_grid_view.dart';
import 'package:ex_piliplus/common/widgets/selection_text.dart';
import 'package:ex_piliplus/models/dynamics/result.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/rich_node_panel.dart';
import 'package:ex_piliplus/utils/extension/iterable_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/selectable_region_ext.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:collection/collection.dart' show IterableExtension;
import 'package:material_ui/material_ui.dart';

import 'package:get/get.dart';

part 'package:ex_piliplus/common/widgets/context_menu/dyn_menu_helper.dart';

Widget content(
  BuildContext context, {
  required int floor,
  required ThemeData theme,
  required DynamicItemModel item,
  required bool isSave,
  required bool isDetail,
  bool timeline = false,
}) {
  final mobile = PlatformUtils.isMobile && !isSave;
  TextSpan? richNodes = richNode(
    context,
    theme: theme,
    floor: floor,
    isDetail: isDetail,
    isSave: isSave,
    timeline: timeline,
    item: item,
  );
  final moduleDynamic = item.modules.moduleDynamic;
  final pics = moduleDynamic?.major?.opus?.pics;
  final text =
      moduleDynamic?.desc?.text ?? moduleDynamic?.major?.opus?.summary?.text;
  return Padding(
    padding: floor == 1
        ? const EdgeInsets.fromLTRB(12, 0, 12, 6)
        : const EdgeInsets.only(bottom: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (moduleDynamic?.topic case final topic?)
          GestureDetector(
            onTap: () => Get.toNamed(
              '/dynTopic',
              parameters: {
                'id': topic.id!.toString(),
                'name': topic.name!,
              },
            ),
            child: Text.rich(
              TextSpan(
                children: [
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Icon(
                        size: 18,
                        CustomIcons.topic_tag,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  TextSpan(text: topic.name),
                ],
              ),
              style: TextStyle(
                fontSize: floor != 1
                    ? 14
                    : isDetail && !isSave
                    ? 16
                    : 15,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
        if (richNodes != null)
          isDetail && floor == 1
              ? SelectionText.rich(
                  richNodes,
                  style: isSave
                      ? const TextStyle(fontSize: 15)
                      : TextStyle(fontSize: 16, height: mobile ? 1.55 : null),
                  contextMenuBuilder: text == null || text.isEmpty
                      ? null
                      : (_, state) => dynTextMenuBuilder(
                          state,
                          text,
                          item.modules.moduleDynamic,
                        ),
                )
              : TextMore.rich(
                  style: floor == 1
                      ? TextStyle(
                          fontSize: mobile ? 15.5 : 15,
                          height: mobile ? 1.48 : null,
                        )
                      : TextStyle(fontSize: 14, height: mobile ? 1.45 : null),
                  richNodes,
                  maxLines: isSave
                      ? null
                      : timeline
                      ? 4
                      : 6,
                  onShowMore: () => PageUtils.pushDynDetail(item, isPush: true),
                  primary: theme.colorScheme.primary,
                ),
        if (mobile && pics != null && pics.isNotEmpty && richNodes != null)
          const SizedBox(height: 8),
        if (pics != null && pics.isNotEmpty)
          ImageGridView(
            fullScreen: true,
            scrollWheelZoom: true,
            picArr: pics
                .map(
                  (item) => ImageModel(
                    width: item.width,
                    height: item.height,
                    url: item.url ?? '',
                    liveUrl: item.liveUrl,
                  ),
                )
                .toList(),
          ),
      ],
    ),
  );
}
