import 'dart:convert';

import 'package:ex_piliplus/http/api.dart';
import 'package:ex_piliplus/http/browser_ua.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/search/search_type.dart';
import 'package:ex_piliplus/models/search/result.dart';
import 'package:ex_piliplus/models/search/suggest.dart';
import 'package:ex_piliplus/models_new/dynamic/dyn_topic_pub_search/data.dart';
import 'package:ex_piliplus/models_new/pgc/pgc_info_model/result.dart';
import 'package:ex_piliplus/models_new/search/search_rcmd/data.dart';
import 'package:ex_piliplus/models_new/search/search_trending/data.dart';
import 'package:ex_piliplus/models_new/video/video_detail/dimension.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/iterable_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/wbi_sign.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ex_piliplus/models_new/pagelist/page_item.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

abstract final class SearchHttp {
  static Map<String, dynamic>? get _desktopIncognitoExtra {
    if (!PlatformUtils.isDesktop) return null;
    if (Accounts.anonymousSearchAccount case final account?) {
      return {'account': account};
    }
    return null;
  }

  // 获取搜索建议
  @pragma('vm:notify-debugger-on-exception')
  static Future<LoadingState<SearchSuggestModel>> searchSuggest({
    required String term,
  }) async {
    final res = await Request().get(
      Api.searchSuggest,
      options: Options(extra: _desktopIncognitoExtra),
      queryParameters: await WbiSign.makSign({
        'term': term,
        'highlight': 0,
        'spmid': 333.1365,
        'web_location': 333.1365,
      }),
    );
    final resData = res.data;
    if (resData is Map && resData['code'] == 0) {
      try {
        return Success(SearchSuggestModel.fromJson(resData['data']['result']));
      } catch (_) {
        if (kDebugMode) rethrow;
      }
    }
    return const Error(null);
  }

  // 分类搜索
  @pragma('vm:notify-debugger-on-exception')
  static Future<LoadingState<R>> searchByType<R extends SearchNumData>({
    required SearchType searchType,
    required String keyword,
    required page,
    String? order,
    int? duration,
    int? tids,
    int? orderSort,
    int? userType,
    int? categoryId,
    int? pubBegin,
    int? pubEnd,
    String? gaiaVtoken,
    required ValueChanged<String> onSuccess,
  }) async {
    final extra = _desktopIncognitoExtra;
    final params = await WbiSign.makSign({
      'search_type': searchType.name,
      'keyword': keyword,
      'page': page,
      if (order != null && order.isNotEmpty) 'order': order,
      'duration': ?duration,
      'tids': ?tids,
      'order_sort': ?orderSort,
      'user_type': ?userType,
      'category_id': ?categoryId,
      'pubtime_begin_s': ?pubBegin,
      'pubtime_end_s': ?pubEnd,
      'page_size': 20,
      'platform': 'pc',
      'web_location': 1430654,
      'gaia_vtoken': ?gaiaVtoken,
    });
    final res = await Request().get(
      searchType.api,
      queryParameters: params,
      options: Options(
        extra: extra,
        headers: {
          if (gaiaVtoken != null) 'cookie': 'x-bili-gaia-vtoken=$gaiaVtoken',
          'origin': 'https://search.bilibili.com',
          'referer':
              'https://search.bilibili.com/${searchType.name}?keyword=${Uri.encodeFull(keyword)}',
          'user-agent': BrowserUa.pc,
        },
      ),
    );
    final resData = res.data;
    if (resData is Map) {
      if (resData['code'] == 0) {
        final Map<String, dynamic> dataData = resData['data'];
        final vVoucher = dataData['v_voucher'];
        if (vVoucher != null) {
          // The verification flow is disabled upstream. Preserve the localized error.
          return Error(
            AppLocalizations.of(Get.context!).searchSecurityCheckTriggered,
          );
        }
        try {
          return Success(
            switch (searchType) {
              .all => SearchVideoData.fromSearchAll(dataData),
              .video => SearchVideoData.fromJson(dataData),
              .media_bangumi || .media_ft => SearchPgcData.fromJson(dataData),
              .live_room => SearchLiveData.fromJson(dataData),
              .bili_user => SearchUserData.fromJson(dataData),
              .article => SearchArticleData.fromJson(dataData),
            } as R,
          );
        } catch (e, s) {
          return Error('$e\n\n$s');
        }
      } else {
        return Error(resData['message'], code: resData['code']);
      }
    } else {
      return Error(AppLocalizations.of(Get.context!).commonServerError);
    }
  }

  @pragma('vm:notify-debugger-on-exception')
  static Future<LoadingState<SearchVideoData>> searchAll({
    required String keyword,
    required page,
    String? order,
    int? duration,
    int? tids,
    int? orderSort,
    int? userType,
    int? categoryId,
    int? pubBegin,
    int? pubEnd,
  }) async {
    final extra = _desktopIncognitoExtra;
    final params = await WbiSign.makSign({
      'keyword': keyword,
      'page': page,
      if (order != null && order.isNotEmpty) 'order': order,
      'duration': ?duration,
      'tids': ?tids,
      'order_sort': ?orderSort,
      'user_type': ?userType,
      'category_id': ?categoryId,
      'pubtime_begin_s': ?pubBegin,
      'pubtime_end_s': ?pubEnd,
    });
    final res = await Request().get(
      Api.searchAll,
      queryParameters: params,
      options: Options(extra: extra),
    );
    if (res.data is! Map) {
      return Error(AppLocalizations.of(Get.context!).commonNoData);
    }
    if (res.data['code'] == 0) {
      try {
        return Success(SearchVideoData.fromSearchAll(res.data['data']));
      } catch (e, s) {
        return Error('$e\n\n$s');
      }
    } else {
      return Error(
        res.data['message'] ?? AppLocalizations.of(Get.context!).commonNoData,
      );
    }
  }

  static Future<int?> ab2c({dynamic aid, dynamic bvid, int? part}) async {
    return (await ab2cWithDimension(aid: aid, bvid: bvid, part: part))?.cid;
  }

  static Future<({int? cid, Dimension? dimension})?> ab2cWithDimension({
    dynamic aid,
    dynamic bvid,
    int? part,
  }) async {
    final res = await Request().get(
      Api.ab2c,
      queryParameters: {
        'aid': ?aid,
        'bvid': ?bvid,
      },
    );
    if (res.data['code'] == 0) {
      if (res.data['data'] case List list) {
        final target = part != null
            ? (list.getOrNull(part - 1) ?? list.firstOrNull)
            : list.firstOrNull;
        if (target != null) {
          return (
            cid: target['cid'] as int?,
            dimension: target['dimension'] == null
                ? null
                : Dimension.fromJson(target['dimension']),
          );
        }
      }
      return null;
    } else {
      SmartDialog.showToast("ab2c error: ${res.data['message']}");
      return null;
    }
  }

  static Future<LoadingState<PgcInfoModel>> pgcInfo({
    dynamic seasonId,
    dynamic epId,
  }) async {
    final res = await Request().get(
      Api.pgcInfo,
      queryParameters: {
        'season_id': ?seasonId,
        'ep_id': ?epId,
      },
    );
    if (res.data['code'] == 0) {
      return Success(PgcInfoModel.fromJson(res.data['result']));
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<PgcInfoModel>> pugvInfo({
    dynamic seasonId,
    dynamic epId,
  }) async {
    final res = await Request().get(
      Api.pugvInfo,
      queryParameters: {
        'season_id': ?seasonId,
        'ep_id': ?epId,
      },
    );
    if (res.data['code'] == 0) {
      return Success(PgcInfoModel.fromJson(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }

  // static Future<LoadingState> episodeInfo({dynamic epId}) async {
  //   final res = await Request().get(
  //     Api.episodeInfo,
  //     queryParameters: {
  //       'ep_id': ?epId,
  //     },
  //   );
  //   if (res.data['code'] == 0) {
  //     return Success(res.data['data']);
  //   } else {
  //     return Error(res.data['message']);
  //   }
  // }

  static Future<LoadingState<SearchTrendingData>> searchTrending({
    int limit = 30,
    bool needsTop = false,
  }) async {
    final res = await Request().get(
      Api.searchTrending,
      options: Options(extra: _desktopIncognitoExtra),
      queryParameters: {
        'limit': limit,
      },
    );
    if (res.data['code'] == 0) {
      return Success(
        SearchTrendingData.fromJson(res.data['data'], needsTop: needsTop),
      );
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<SearchRcmdData>> searchRecommend() async {
    final res = await Request().get(
      Api.searchRecommend,
      queryParameters: {
        'build': 8430300,
        'channel': 'master',
        'version': '8.43.0',
        'c_locale': 'zh_CN',
        'mobi_app': 'android',
        'platform': 'android',
        's_locale': 'zh_CN',
        'from': 2,
      },
    );
    if (res.data['code'] == 0) {
      return Success(SearchRcmdData.fromJson(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }

  static Future<LoadingState<TopicPubSearchData>> topicPubSearch({
    required String keywords,
    String content = '',
    required int pageNum,
  }) async {
    final res = await Request().get(
      Api.topicPubSearch,
      queryParameters: {
        'keywords': keywords,
        'content': content,
        if (pageNum == 1) ...{
          'page_size': 20,
          'page_num': 1,
        } else
          'offset': 20 * (pageNum - 1),
        'web_location': 333.1365,
      },
    );
    if (res.data['code'] == 0) {
      return Success(TopicPubSearchData.fromJson(res.data['data']));
    } else {
      return Error(res.data['message']);
    }
  }
}
