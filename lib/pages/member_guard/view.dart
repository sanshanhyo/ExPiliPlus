import 'package:ex_piliplus/common/widgets/media_library.dart';
import 'package:ex_piliplus/utils/color_utils.dart';
import 'package:ex_piliplus/common/widgets/flutter/list_tile.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/common/widgets/view_sliver_safe_area.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models_new/member_guard/guard_top_list.dart';
import 'package:ex_piliplus/pages/member_guard/controller.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/widget_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart' hide ListTile;
import 'package:get/get.dart';

class MemberGuard extends StatefulWidget {
  const MemberGuard({super.key});

  @override
  State<MemberGuard> createState() => _MemberGuardState();

  static Future<void>? toMemberGuard({
    required Object mid,
    required String name,
    required Object? count,
  }) {
    return Get.toNamed(
      '/memberGuard',
      arguments: {
        'ruid': mid,
        'name': name,
        'count': count,
      },
    );
  }
}

class _MemberGuardState extends State<MemberGuard> {
  late final String _userName;
  late final Object? _count;
  late final MemberGuardController _controller;

  @override
  void initState() {
    super.initState();
    final args = Get.arguments;
    _userName = args['name'];
    _count = args['count'];
    _controller = Get.put(
      MemberGuardController(),
      tag: args['ruid'].toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = Text(
      _count == null
          ? context.l10n.memberGuardTitle(_userName)
          : context.l10n.memberGuardTitleWithCount(_userName, _count),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: PlatformUtils.isMobile
          ? LibraryAppBar(title: title)
          : AppBar(title: title),
      body: refreshIndicator(
        onRefresh: _controller.onRefresh,
        child: CustomScrollView(
          slivers: [
            ViewSliverSafeArea(
              sliver: Obx(() => _buildBody(_controller.loadingState.value)),
            ),
          ],
        ),
      ).constraintWidth(),
    );
  }

  Widget _buildBody(LoadingState<List<GuardItem>?> state) {
    switch (state) {
      case Loading():
        return linearLoading;
      case Success<List<GuardItem>?>(:final response):
        if (PlatformUtils.isMobile &&
            _controller.tops.isEmpty &&
            (response == null || response.isEmpty)) {
          return HttpError(onReload: _controller.onReload);
        }
        return SliverMainAxisGroup(
          slivers: [
            if (PlatformUtils.isMobile)
              SliverToBoxAdapter(
                child: MobileGuardPodium(
                  leaders: _controller.tops,
                  avatar: _avatar,
                  onOpen: (item) => Get.toNamed('/member?mid=${item.uid}'),
                ),
              )
            else
              _buildTopItems(),
            if (response!.isNotEmpty)
              SliverPadding(
                padding: const .only(top: 10),
                sliver: SliverList.separated(
                  itemCount: response.length,
                  itemBuilder: (context, index) {
                    if (index == response.length - 1) {
                      _controller.onLoadMore();
                    }

                    final item = response[index];
                    if (PlatformUtils.isMobile) {
                      return InkWell(
                        onTap: () => Get.toNamed('/member?mid=${item.uid}'),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Row(
                            spacing: 12,
                            children: [
                              SizedBox(
                                width: 26,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    '${index + _controller.tops.length + 1}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                ),
                              ),
                              _avatar(item.face, 42, item.guardLevel),
                              Expanded(
                                child: Container(
                                  alignment: AlignmentDirectional.centerStart,
                                  constraints: const BoxConstraints(
                                    minHeight: 74,
                                  ),
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        color: ColorScheme.of(context)
                                            .outlineVariant
                                            .withValues(alpha: .36),
                                        width: .6,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    item.username,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    return ListTile(
                      safeArea: false,
                      visualDensity: .comfortable,
                      onTap: () => Get.toNamed('/member?mid=${item.uid}'),
                      leading: _avatar(item.face, 32, item.guardLevel),
                      title: Text(
                        item.username,
                        style: const TextStyle(fontSize: 14),
                      ),
                    );
                  },
                  separatorBuilder: (_, _) => const SizedBox(height: 4),
                ),
              ),
          ],
        );
      case Error(:final errMsg):
        return HttpError(errMsg: errMsg, onReload: _controller.onReload);
    }
  }

  Widget _buildTopItem(GuardItem item, double size) {
    final child = GestureDetector(
      behavior: .opaque,
      onTap: () => Get.toNamed('/member?mid=${item.uid}'),
      child: Padding(
        padding: const .symmetric(vertical: 10.0),
        child: Column(
          spacing: 5,
          mainAxisSize: .min,
          children: [
            SizedBox(
              height: 67.5, // 50 * 1.35
              child: Align(
                alignment: .bottomCenter,
                child: _avatar(item.face, size, item.guardLevel),
              ),
            ),
            Text(item.username, maxLines: 1, overflow: .ellipsis),
          ],
        ),
      ),
    );
    if (PlatformUtils.isDesktop) {
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: child,
      );
    }
    return child;
  }

  Widget _buildTopItems() {
    final Widget first;
    final Widget second;
    final Widget third;
    if (_controller.tops.firstOrNull case final item?) {
      first = _buildTopItem(item, 50);
    } else {
      first = const SizedBox.shrink();
    }
    if (_controller.tops.elementAtOrNull(1) case final item?) {
      second = _buildTopItem(item, 42);
    } else {
      second = const SizedBox.shrink();
    }
    if (_controller.tops.elementAtOrNull(2) case final item?) {
      third = _buildTopItem(item, 42);
    } else {
      third = const SizedBox.shrink();
    }
    return SliverToBoxAdapter(
      child: Row(
        children: [
          Expanded(child: second),
          Expanded(child: first),
          Expanded(child: third),
        ],
      ),
    );
  }

  static String? _pendantUrl(int guardLevel) => switch (guardLevel) {
    1 => 'https://i0.hdslb.com/bfs/live/a454275dea465ac15a03f121f0d7edaf96e30bcf.png',
    2 => 'https://i0.hdslb.com/bfs/live/3b46129e796df42ec7356fcba77c8a79d47db682.png',
    3 => 'https://i0.hdslb.com/bfs/live/80f732943cc3367029df65e267960d56736a82ee.png',
    _ => null,
  };

  static Widget _avatar(String url, double size, int guardLevel) {
    final pendentSize = 1.35 * size;
    return Stack(
      clipBehavior: .none,
      alignment: .center,
      children: [
        NetworkImgLayer(
          src: url,
          width: size,
          height: size,
          type: .avatar,
        ),
        if (_pendantUrl(guardLevel) != null)
          NetworkImgLayer(
            type: .emote,
            width: pendentSize,
            height: pendentSize,
            src: _pendantUrl(guardLevel),
            getPlaceHolder: () => const SizedBox.shrink(),
          ),
      ],
    );
  }
}

class MobileGuardPodium extends StatelessWidget {
  const MobileGuardPodium({
    super.key,
    required this.leaders,
    required this.avatar,
    required this.onOpen,
  });
  final List<GuardItem> leaders;
  final Widget Function(String, double, int) avatar;
  final ValueChanged<GuardItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 22, 12, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: 6,
        children: [
          for (final i in const [1, 0, 2])
            Expanded(
              child: leaders.length > i
                  ? _slot(colors, leaders[i], i)
                  : const SizedBox.shrink(),
            ),
        ],
      ),
    );
  }

  Widget _slot(ColorScheme colors, GuardItem item, int rank) {
    final medal = ColourUtils.index2Color(rank, colors.primary);
    final radius = BorderRadius.circular(20);
    return Material(
      clipBehavior: Clip.antiAlias,
      borderRadius: radius,
      color: colors.surfaceContainer,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              medal.withValues(alpha: .23),
              medal.withValues(alpha: .025),
            ],
          ),
          borderRadius: radius,
          border: Border.all(color: medal.withValues(alpha: .32), width: .7),
        ),
        child: InkWell(
          onTap: () => onOpen(item),
          child: Padding(
            padding: EdgeInsets.fromLTRB(6, rank == 0 ? 20 : 12, 6, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 9,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: avatar(
                    item.face,
                    rank == 0 ? 56 : 43,
                    item.guardLevel,
                  ),
                ),
                Text(
                  item.username,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                CircleAvatar(
                  radius: 13,
                  backgroundColor: medal,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${rank + 1}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
