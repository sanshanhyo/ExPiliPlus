import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/tool_app_bar.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/common/widgets/flutter/refresh_indicator.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/view_safe_area.dart';
import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/models/common/image_type.dart';
import 'package:ex_piliplus/models_new/match/match_info/contest.dart';
import 'package:ex_piliplus/pages/common/dyn/common_dyn_page.dart';
import 'package:ex_piliplus/pages/common/fab_mixin.dart'
    show NoBottomPaddingFabLocation;
import 'package:ex_piliplus/pages/match_info/controller.dart';
import 'package:ex_piliplus/pages/match_info/widgets/match_info_item.dart';
import 'package:ex_piliplus/pages/video/reply_reply/view.dart';
import 'package:ex_piliplus/utils/date_utils.dart';
import 'package:ex_piliplus/utils/extension/get_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/widget_ext.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

class MatchInfoPage extends StatefulWidget {
  const MatchInfoPage({super.key});

  @override
  State<MatchInfoPage> createState() => _MatchInfoPageState();
}

class _MatchInfoPageState extends CommonDynPageState<MatchInfoPage> {
  @override
  final MatchInfoController controller = Get.putOrFind(
    MatchInfoController.new,
    tag: Get.parameters['cid']!,
  );

  @override
  dynamic get arguments => null;

  @override
  Widget build(BuildContext context) {
    final child = Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: toolAppBar(title: Text(context.l10n.matchDetails)),
      body: ViewSafeArea(
        child: refreshIndicator(
          onRefresh: controller.onRefresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              Obx(() => _buildInfo(controller.infoState.value)),
              buildReplyHeader(),
              Obx(() => replyList(controller.loadingState.value)),
            ],
          ),
        ),
      ).constraintWidth(),
      floatingActionButtonLocation: const NoBottomPaddingFabLocation(),
      floatingActionButton: SlideTransition(
        position: fabAnimation,
        child: fabButton,
      ),
    );
    return fabAnimWrapper(child: child);
  }

  Widget _status(Widget child) =>
      PlatformUtils.isMobile ? Flexible(flex: 2, child: child) : child;

  Widget _buildInfo(LoadingState<MatchContest?> infoState) {
    if (PlatformUtils.isMobile) {
      if (infoState is Loading) {
        return const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(28),
            child: Center(child: GlassMotion.dots()),
          ),
        );
      }
      if (infoState case Error(:final errMsg)) {
        return HttpError(errMsg: errMsg, onReload: controller.getMatchInfo);
      }
    }
    if (infoState case Success(:final response?)) {
      try {
        final scoreboard = Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            spacing: 12,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Text(
                  '${response.season?.title ?? ''}  ${response.gameStage ?? ''}',
                ),
              ),
              Row(
                spacing: PlatformUtils.isMobile ? 8 : 20,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (response.homeTeam != null)
                    Expanded(
                      child: Align(
                        alignment: const Alignment(0.8, 1),
                        child: buildTeamInfo(response.homeTeam!),
                      ),
                    ),
                  _status(
                    Column(
                      spacing: 10,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (response.homeTeam != null)
                          Text(
                            response.contestStatus == 1
                                ? 'VS'
                                : '${response.homeScore} : ${response.awayScore}',
                            style: const TextStyle(
                              fontSize: 25,
                              fontWeight: .bold,
                              letterSpacing: 1.5,
                            ),
                          )
                        else if (response.season?.logo != null)
                          NetworkImgLayer(
                            width: 50,
                            height: 50,
                            src: 'https://i1.hdslb.com${response.season!.logo}',
                            type: ImageType.emote,
                          ),
                        if (response.contestStatus == 2)
                          FilledButton.tonal(
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              shape: const RoundedRectangleBorder(
                                borderRadius: BorderRadius.all(
                                  Radius.circular(6),
                                ),
                              ),
                              visualDensity: VisualDensity.compact,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () =>
                                PageUtils.toLiveRoom(response.liveRoom),
                            child: Text(
                              context.l10n.matchWatchLive,
                              textAlign: TextAlign.center,
                            ),
                          )
                        else if (response.contestStatus == 3)
                          Text(
                            context.l10n.matchEndedAt(
                              DateFormatUtils.dateFormat(response.stime),
                            ),
                            style: TextStyle(
                              color: theme.colorScheme.outline,
                            ),
                          )
                        else if (response.contestStatus == 1)
                          Text(
                            DateFormatUtils.format(
                              response.stime,
                              format: DateFormat('yy-MM-dd HH:mm'),
                            ),
                            style: TextStyle(
                              color: theme.colorScheme.outline,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (response.awayTeam != null)
                    Expanded(
                      child: Align(
                        alignment: const Alignment(-0.8, -1),
                        child: buildTeamInfo(response.awayTeam!),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
        return SliverToBoxAdapter(
          child: PlatformUtils.isMobile
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                  child: GlassSurface(
                    level: GlassLevel.light,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: scoreboard,
                  ),
                )
              : scoreboard,
        );
      } catch (_) {
        return const SliverToBoxAdapter();
      }
    }
    return const SliverToBoxAdapter();
  }

  @override
  void replyReply(BuildContext context, ReplyInfo replyItem, int? id) {
    Get.to(
      Scaffold(
        resizeToAvoidBottomInset: false,
        appBar: toolAppBar(
          title: Text(context.l10n.replyDetails),
          shape: Border(
            bottom: BorderSide(
              color: theme.colorScheme.outline.withValues(alpha: 0.1),
            ),
          ),
        ),
        body: ViewSafeArea(
          child: VideoReplyReplyPanel(
            enableSlide: false,
            id: id,
            oid: replyItem.oid.toInt(),
            rpid: replyItem.id.toInt(),
            isVideoDetail: false,
            replyType: controller.replyType,
            firstFloor: replyItem,
          ),
        ).constraintWidth(),
      ),
    );
  }
}
