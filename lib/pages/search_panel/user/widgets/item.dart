import 'package:yuri/services/lua/lua_video_hooks.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/pages/search_panel/mobile_result_items.dart';
import 'package:yuri/common/widgets/pendant_avatar.dart';
import 'package:yuri/models/search/result.dart';
import 'package:yuri/utils/bili_utils.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/num_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_navigation/src/extension_navigation.dart';

class SearchUserItem extends StatelessWidget {
  const SearchUserItem({
    super.key,
    required this.item,
  });

  final SearchUserItemModel item;

  @override
  Widget build(BuildContext context) {
    if (PlatformUtils.isMobile) {
      return MobileUserResult(
        item: item,
        onTap: () => Get.toNamed('/member?mid=${item.mid}'),
      );
    }
    final theme = Theme.of(context);
    final style = TextStyle(
      fontSize: theme.textTheme.labelSmall!.fontSize,
      color: theme.colorScheme.outline,
    );
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => Get.toNamed('/member?mid=${item.mid}'),
        child: Row(
          children: [
            const SizedBox(width: 15),
            PendantAvatar(
              item.upic,
              size: 42,
              officialType: item.officialVerify?.type,
              liveBottom: -5,
              liveFontSize: 11,
              roomId: item.isLive == 1 ? item.roomId : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.max,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          item.uname!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                          ),
                        ),
                      ),
                      LuaContentBadge(item: item),
                      const SizedBox(width: 6),
                      BiliUtils.levelPicture(
                        item.level!,
                        isSeniorMember: item.isSeniorMember == 1,
                        height: 11,
                      ),
                    ],
                  ),
                  Text(
                    context.l10n.memberFollowersAndVideos(
                      NumUtils.numFormat(item.fans),
                      NumUtils.numFormat(item.videos),
                    ),
                    style: style,
                  ),
                  if (item.officialVerify?.desc?.isNotEmpty == true)
                    Text(
                      item.officialVerify!.desc!,
                      style: style,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
