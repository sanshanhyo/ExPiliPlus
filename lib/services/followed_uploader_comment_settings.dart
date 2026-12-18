import 'package:dio/dio.dart';
import 'package:ex_piliplus/http/api.dart';
import 'package:ex_piliplus/http/init.dart';
import 'package:ex_piliplus/services/followed_uploader_filter.dart';
import 'package:ex_piliplus/services/followed_uploader_reply_filter.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart';

abstract final class FollowedUploaderCommentSettings {
  static const storageKey = SettingBoxKey.replyFollowedUploaderMids;
  static final revision = ValueNotifier(0);
  static Object? _stored;
  static Set<int> _targets = const {};

  static Set<int> get targets {
    final stored = GStorage.setting.get(storageKey);
    if (!identical(stored, _stored)) {
      _stored = stored;
      _targets = stored is Iterable
          ? Set.unmodifiable(stored.whereType<int>().where((mid) => mid > 0))
          : const {};
    }
    return _targets;
  }

  static Future<void> setTargets(Iterable<int> mids) async {
    final value = mids.where((mid) => mid > 0).toSet().toList()..sort();
    await GStorage.setting.put(storageKey, value);
    revision.value++;
  }

  static final filter = FollowedUploaderFilter(
    scope: () {
      final selected = targets;
      // Disabled filtering must not initialize networking or anonymous accounts.
      if (selected.isEmpty) {
        return FollowedUploaderScope(account: null, targets: selected);
      }
      final account = Accounts.main;
      return FollowedUploaderScope(
        account: account.isLogin ? account : null,
        targets: selected,
      );
    },
    fetch: _fetchVisibleFollowings,
  );

  static final replyFilter = FollowedUploaderReplyFilter(filter);

  static Future<VisibleFollowingPage?> _fetchVisibleFollowings(
    int authorMid,
    int page,
    CancelToken cancelToken,
  ) async {
    final account = Accounts.main;
    if (!account.isLogin) return null;
    Request();
    // No background retry or toast. The queue owns timeout and request budgets.
    final response = await Request.dio.get<dynamic>(
      Api.followings,
      queryParameters: {
        'vmid': authorMid,
        'pn': page,
        'ps': FollowedUploaderFilter.pageSize,
        'order': 'desc',
        'order_type': '',
      },
      options: Options(
        extra: {'account': account, '_rt': Pref.retryCount},
        headers: {
          'referer': 'https://space.bilibili.com/$authorMid/fans/follow',
        },
      ),
      cancelToken: cancelToken,
    );
    final data = response.data;
    if (data is! Map || data['code'] != 0 || data['data'] is! Map) return null;
    final body = data['data'] as Map;
    final items = body['list'];
    if (items is! List || items.length > FollowedUploaderFilter.pageSize) {
      return null;
    }
    final mids = <int>[];
    for (final item in items) {
      if (item is! Map || item['mid'] is! int || item['mid'] <= 0) return null;
      mids.add(item['mid'] as int);
    }
    return VisibleFollowingPage(
      mids,
      total: body['total'] is int ? body['total'] as int : null,
    );
  }
}
