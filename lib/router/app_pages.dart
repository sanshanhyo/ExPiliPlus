import 'package:ex_piliplus/services/app_webview_environment.dart';
import 'package:ex_piliplus/pages/article/view.dart';
import 'package:ex_piliplus/pages/article_list/view.dart';
import 'package:ex_piliplus/pages/audio/view.dart';
import 'package:ex_piliplus/pages/blacklist/view.dart';
import 'package:ex_piliplus/pages/bubble/view.dart';
import 'package:ex_piliplus/pages/danmaku_block/view.dart';
import 'package:ex_piliplus/pages/dlna/view.dart';
import 'package:ex_piliplus/pages/dynamics/view.dart';
import 'package:ex_piliplus/pages/dynamics_create_vote/view.dart';
import 'package:ex_piliplus/pages/dynamics_detail/view.dart';
import 'package:ex_piliplus/pages/dynamics_topic/view.dart';
import 'package:ex_piliplus/pages/dynamics_topic_rcmd/view.dart';
import 'package:ex_piliplus/pages/fan/view.dart';
import 'package:ex_piliplus/pages/fans_medal/view.dart';
import 'package:ex_piliplus/pages/fav/view.dart';
import 'package:ex_piliplus/pages/fav_create/view.dart';
import 'package:ex_piliplus/pages/fav_detail/view.dart';
import 'package:ex_piliplus/pages/fav_search/view.dart';
import 'package:ex_piliplus/pages/follow/view.dart';
import 'package:ex_piliplus/pages/follow/mobile_relations.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/pages/follow_search/view.dart';
import 'package:ex_piliplus/pages/follow_type/follow_same/view.dart';
import 'package:ex_piliplus/pages/follow_type/followed/view.dart';
import 'package:ex_piliplus/pages/history/view.dart';
import 'package:ex_piliplus/pages/history_stats/view.dart';
import 'package:ex_piliplus/pages/history_search/view.dart';
import 'package:ex_piliplus/pages/home/view.dart';
import 'package:ex_piliplus/pages/hot/view.dart';
import 'package:ex_piliplus/pages/later/view.dart';
import 'package:ex_piliplus/pages/later_search/view.dart';
import 'package:ex_piliplus/pages/live_dm_block/view.dart';
import 'package:ex_piliplus/pages/live_room/view.dart';
import 'package:ex_piliplus/pages/login/view.dart';
import 'package:ex_piliplus/pages/main_reply/mobile_main_reply.dart';
import 'package:ex_piliplus/pages/main_reply/view.dart';
import 'package:ex_piliplus/pages/match_info/view.dart';
import 'package:ex_piliplus/pages/member/view.dart';
import 'package:ex_piliplus/pages/member_dynamics/view.dart';
import 'package:ex_piliplus/pages/member_guard/view.dart';
import 'package:ex_piliplus/pages/member_profile/view.dart';
import 'package:ex_piliplus/pages/member_search/view.dart';
import 'package:ex_piliplus/pages/member_upower_rank/view.dart';
import 'package:ex_piliplus/pages/member_video_web/archive/view.dart';
import 'package:ex_piliplus/pages/member_video_web/season_series/view.dart';
import 'package:ex_piliplus/pages/msg_feed_top/at_me/view.dart';
import 'package:ex_piliplus/pages/msg_feed_top/like_detail/view.dart';
import 'package:ex_piliplus/pages/msg_feed_top/like_me/view.dart';
import 'package:ex_piliplus/pages/msg_feed_top/reply_me/view.dart';
import 'package:ex_piliplus/pages/msg_feed_top/sys_msg/view.dart';
import 'package:ex_piliplus/pages/music/view.dart';
import 'package:ex_piliplus/pages/my_reply/view.dart';
import 'package:ex_piliplus/pages/onboarding/view.dart';
import 'package:ex_piliplus/pages/pgc_detail/view.dart';
import 'package:ex_piliplus/router/pgc_destination.dart';
import 'package:ex_piliplus/pages/popular_precious/view.dart';
import 'package:ex_piliplus/pages/popular_series/view.dart';
import 'package:ex_piliplus/pages/prediction/view.dart';
import 'package:ex_piliplus/pages/root/view.dart';
import 'package:ex_piliplus/pages/search/view.dart';
import 'package:ex_piliplus/pages/search_result/view.dart';
import 'package:ex_piliplus/pages/search_trending/view.dart';
import 'package:ex_piliplus/pages/sync_play/view.dart';
import 'package:ex_piliplus/pages/setting/pages/bar_set.dart';
import 'package:ex_piliplus/pages/setting/pages/color_select.dart';
import 'package:ex_piliplus/pages/setting/pages/display_mode.dart';
import 'package:ex_piliplus/pages/setting/pages/font_size_select.dart';
import 'package:ex_piliplus/pages/setting/pages/logs.dart';
import 'package:ex_piliplus/pages/setting/pages/play_speed_set.dart';
import 'package:ex_piliplus/pages/setting/view.dart';
import 'package:ex_piliplus/pages/settings_search/view.dart';
import 'package:ex_piliplus/pages/space_setting/view.dart';
import 'package:ex_piliplus/pages/sponsor_block/view.dart';
import 'package:ex_piliplus/pages/subscription/view.dart';
import 'package:ex_piliplus/pages/subscription_detail/view.dart';
import 'package:ex_piliplus/pages/video/view.dart';
import 'package:ex_piliplus/pages/webview/view.dart';
import 'package:ex_piliplus/pages/whisper/view.dart';
import 'package:ex_piliplus/pages/whisper_detail/view.dart';
import 'package:ex_piliplus/pages/download/download/view.dart';

import 'package:get/get.dart';
import 'package:ex_piliplus/services/prediction_loader.dart';
import 'package:ex_piliplus/services/coin_balance_refresh.dart';
import 'package:ex_piliplus/services/prediction_participation_service.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/prediction_square.dart';

class Routes {
  static final List<GetPage<dynamic>> getPages = [
    GetPage(name: '/', page: () => const RootPage()),
    GetPage(name: '/onboarding', page: () => const OnboardingPage()),
    // 首页(推荐)
    GetPage(name: '/home', page: () => const HomePage()),
    // 热门
    GetPage(name: '/hot', page: () => const HotPage()),
    GetPage(
      name: PgcDestination.path,
      page: () => MobilePgcDetailPage(
        seasonId: PgcDestination.id(Get.parameters['seasonId']),
        epId: PgcDestination.id(Get.parameters['epId']),
      ),
    ),
    // 视频详情
    GetPage(name: '/videoV', page: () => const VideoDetailPageV()),
    GetPage(name: '/syncPlay', page: () => const SyncPlayPage()),
    //
    GetPage(name: '/webview', page: () => const WebviewPage()),
    GetPage(
      name: '/prediction',
      page: () {
        final requested = Uri.tryParse(
          Get.parameters['url'] ?? PredictionSquare.url,
        );
        final source =
            requested != null && PredictionSquare.isOfficialUrl(requested)
            ? requested
            : Uri.parse(PredictionSquare.url);
        final loader = PredictionLoader(
          webViewEnvironment: AppWebViewEnvironment.current,
        );
        final participation = PredictionParticipationService(
          webViewEnvironment: AppWebViewEnvironment.current,
        );
        return PredictionPage(
          source: source,
          load: loader.load,
          loadMore: loader.loadMore,
          disposeLoader: () {
            loader.dispose();
            participation.dispose();
          },
          loadForm: (item, count) =>
              participation.loadForm(source, item, count),
          submit: participation.submit,
          refreshAccountBalance: () async {
            await CoinBalanceRefresh.refresh();
          },
          disposeParticipation: participation.dispose,
          continueOfficial: () async {
            final headless = participation.takeWebview();
            if (headless != null) {
              await Get.to<void>(
                () => WebviewPage(
                  url: source.toString(),
                  headlessWebView: headless,
                ),
              );
            } else {
              await Get.toNamed<void>(
                '/webview',
                parameters: PredictionSquare.webviewParameters(source),
              );
            }
          },
          openOfficial: (uri) => PageUtils.toDupNamed(
            '/webview',
            parameters: PredictionSquare.webviewParameters(uri),
          ),
          openQuestion: (uri, question, loadedCount) async {
            await Get.toNamed<void>(
              '/webview',
              parameters: PredictionSquare.webviewParameters(
                uri,
                question,
                loadedCount,
              ),
              preventDuplicates: false,
            );
          },
        );
      },
    ),
    // 设置
    GetPage(name: '/setting', page: () => const SettingPage()),
    //
    GetPage(name: '/fav', page: () => const FavPage()),
    //
    GetPage(name: '/favDetail', page: () => const FavDetailPage()),
    // 稍后再看
    GetPage(name: '/later', page: () => const LaterPage()),
    // 历史记录
    GetPage(name: '/history', page: () => const HistoryPage()),
    // 搜索页面
    GetPage(name: '/search', page: () => const SearchPage()),
    // 搜索结果
    GetPage(name: '/searchResult', page: () => const SearchResultPage()),
    // 动态
    GetPage(name: '/dynamics', page: () => const DynamicsPage()),
    // 动态详情
    GetPage(name: '/dynamicDetail', page: () => const DynamicDetailPage()),
    // 关注
    GetPage(
      name: '/follow',
      page: () => PlatformUtils.isMobile
          ? const MobileRelationsPage(fansFirst: false)
          : const FollowPage(),
    ),
    // 粉丝
    GetPage(
      name: '/fan',
      page: () => PlatformUtils.isMobile
          ? const MobileRelationsPage(fansFirst: true)
          : const FansPage(),
    ),
    // 直播详情
    GetPage(name: '/liveRoom', page: () => const LiveRoomPage()),
    // 用户中心
    GetPage(name: '/member', page: () => const MemberPage()),
    GetPage(name: '/memberSearch', page: () => const MemberSearchPage()),
    //
    GetPage(name: '/blackListPage', page: () => const BlackListPage()),
    GetPage(name: '/colorSetting', page: () => const ColorSelectPage()),
    GetPage(name: '/fontSizeSetting', page: () => const FontSizeSelectPage()),
    // 屏幕帧率
    GetPage(name: '/displayModeSetting', page: () => const SetDisplayMode()),
    //
    GetPage(name: '/articlePage', page: () => const ArticlePage()),

    // 历史记录搜索
    GetPage(name: '/playSpeedSet', page: () => const PlaySpeedPage()),
    // 收藏搜索
    GetPage(name: '/favSearch', page: () => const FavSearchPage()),
    GetPage(name: '/historySearch', page: () => const HistorySearchPage()),
    GetPage(name: '/historyStats', page: () => const HistoryStatisticsPage()),
    GetPage(name: '/laterSearch', page: () => const LaterSearchPage()),
    GetPage(name: '/followSearch', page: () => const FollowSearchPage()),
    // 消息页面
    GetPage(name: '/whisper', page: () => const WhisperPage()),
    // 私信详情
    GetPage(name: '/whisperDetail', page: () => const WhisperDetailPage()),
    // 回复我的
    GetPage(name: '/replyMe', page: () => const ReplyMePage()),
    // @我的
    GetPage(name: '/atMe', page: () => const AtMePage()),
    // 收到的赞
    GetPage(name: '/likeMe', page: () => const LikeMePage()),
    // 系统消息
    GetPage(name: '/sysMsg', page: () => const SysMsgPage()),
    // 登录页面
    GetPage(name: '/loginPage', page: () => const LoginPage()),
    // 用户动态
    GetPage(name: '/memberDynamics', page: () => const MemberDynamicsPage()),
    // 日志
    GetPage(name: '/logs', page: () => const LogsPage()),
    // 订阅
    GetPage(name: '/subscription', page: () => const SubPage()),
    // 订阅详情
    GetPage(name: '/subDetail', page: () => const SubDetailPage()),
    // 弹幕屏蔽管理
    GetPage(name: '/danmakuBlock', page: () => const DanmakuBlockPage()),
    GetPage(name: '/smartSkip', page: () => const SmartSkipPage()),
    GetPage(name: '/sponsorBlock', page: () => const SponsorBlockPage()),
    GetPage(name: '/createFav', page: () => const CreateFavPage()),
    GetPage(name: '/editProfile', page: () => const EditProfilePage()),
    GetPage(name: '/settingsSearch', page: () => const SettingsSearchPage()),
    GetPage(name: '/searchTrending', page: () => const SearchTrendingPage()),
    GetPage(name: '/dynTopic', page: () => const DynTopicPage()),
    GetPage(name: '/articleList', page: () => const ArticleListPage()),
    GetPage(name: '/barSetting', page: () => const BarSetPage()),
    GetPage(name: '/upowerRank', page: () => const UpowerRankPage()),
    GetPage(name: '/spaceSetting', page: () => const SpaceSettingPage()),
    GetPage(name: '/dynTopicRcmd', page: () => const DynTopicRcmdPage()),
    GetPage(name: '/matchInfo', page: () => const MatchInfoPage()),
    GetPage(name: '/msgLikeDetail', page: () => const LikeDetailPage()),
    GetPage(name: '/liveDmBlockPage', page: () => const LiveDmBlockPage()),
    GetPage(name: '/createVote', page: () => const CreateVotePage()),
    GetPage(name: '/musicDetail', page: () => const MusicDetailPage()),
    GetPage(name: '/popularSeries', page: () => const PopularSeriesPage()),
    GetPage(name: '/popularPrecious', page: () => const PopularPreciousPage()),
    GetPage(name: '/audio', page: () => const AudioPage()),
    GetPage(
      name: '/mainReply',
      page: () => PlatformUtils.isMobile
          ? const MobileMainReplyPage()
          : const MainReplyPage(),
    ),
    GetPage(name: '/followed', page: () => const FollowedPage()),
    GetPage(name: '/sameFollowing', page: () => const FollowSamePage()),
    GetPage(name: '/download', page: () => const DownloadPage()),
    GetPage(name: '/dlna', page: () => const DLNAPage()),
    GetPage(name: '/myReply', page: () => const MyReply()),
    GetPage(name: '/videoWeb', page: () => const MemberVideoWeb()),
    GetPage(name: '/ssWeb', page: () => const MemberSSWeb()),
    GetPage(name: '/memberGuard', page: () => const MemberGuard()),
    GetPage(name: '/bubble', page: () => const BubblePage()),
    GetPage(name: '/fansMedal', page: () => const FansMedalPage()),
  ];
}
