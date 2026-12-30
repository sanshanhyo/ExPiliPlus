import 'package:yuri/pages/follow_type/followed/controller.dart';
import 'package:yuri/pages/follow_type/view.dart';
import 'package:yuri/utils/extension/get_ext.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/parse_int.dart';
import 'package:yuri/utils/platform_utils.dart';
import 'package:yuri/utils/utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class FollowedPage extends StatefulWidget {
  const FollowedPage({super.key});

  @override
  State<FollowedPage> createState() => _FollowedPageState();

  static void toFollowedPage({dynamic mid, String? name}) {
    if (mid == null) return;
    Get.toNamed(
      '/followed',
      arguments: {
        'mid': safeToInt(mid),
        'name': name,
      },
    );
  }
}

class _FollowedPageState extends FollowTypePageState<FollowedPage> {
  @override
  final controller = Get.putOrFind(
    FollowedController.new,
    tag: Get.arguments?['mid']?.toString() ?? Utils.generateRandomString(8),
  );

  @override
  bool get mobileRows => PlatformUtils.isMobile;

  @override
  PreferredSizeWidget get appBar => AppBar(
    title: Obx(
      () => Text(
        context.l10n.followAlsoFollowed(
          controller.total.value,
          controller.name.value ?? context.l10n.followUnknownPerson,
        ),
      ),
    ),
  );
}
