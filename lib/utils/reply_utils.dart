import 'dart:io' show Platform;

import 'package:ex_piliplus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/reply.dart';
import 'package:ex_piliplus/models/common/reply/reply_sort_type.dart';
import 'package:ex_piliplus/pages/common/reply/desktop_reply_check_notice.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/android/android_helper.dart';
import 'package:ex_piliplus/utils/extension/iterable_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/theme_ext.dart';
import 'package:ex_piliplus/utils/id_utils.dart';
import 'package:ex_piliplus/utils/reply_visibility.dart';
import 'package:ex_piliplus/utils/theme_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

abstract final class ReplyUtils {
  static final _notice = DesktopReplyCheckNotice();

  static void _showResult(String message, {VoidCallback? onAppeal}) {
    final overlay = Get.key.currentState?.overlay;
    if (overlay == null) return;
    final l10n = overlay.context.l10n;
    _notice.show(
      overlay,
      title: l10n.replyCheckResult,
      message: message,
      closeLabel: l10n.commonClose,
      appeal: onAppeal == null
          ? null
          : (label: l10n.replyAppeal, open: onAppeal),
    );
  }

  static void onCheckReply({
    required ReplyInfo replyInfo,
    required bool biliSendCommAntifraud,
    required sourceId,
    required bool isManual,
  }) {
    try {
      final account = Accounts.main.mid;
      final revision = Accounts.mainRevision.value;
      _checkReply(
        revision: revision,
        record: (status) {
          if (revision != Accounts.mainRevision.value) return;
          ReplyVisibilityStore.remember(replyInfo, account, status).catchError(
            (Object _) {}, // Optional local status must not block the result.
          );
        },
        oid: replyInfo.oid.toInt(),
        type: replyInfo.type.toInt(),
        id: replyInfo.id.toInt(),
        message: replyInfo.content.message,
        //
        root: replyInfo.root.toInt(),
        parent: replyInfo.parent.toInt(),
        ctime: replyInfo.ctime.toInt(),
        pictures: replyInfo.content.pictures
            .map((item) => item.toProto3Json())
            .toList(),
        mid: replyInfo.mid.toInt(),
        //
        isManual: isManual,
        biliSendCommAntifraud: biliSendCommAntifraud,
        sourceId: sourceId,
      ).catchError((Object _) {
        final context = Get.context;
        if (revision == Accounts.mainRevision.value &&
            context != null &&
            context.mounted) {
          _showResult(context.l10n.commonDataUnavailable);
        }
      });
    } catch (e) {
      _showResult(e.toString());
    }
  }

  // ref https://github.com/freedom-introvert/biliSendCommAntifraud
  static Future<void> _checkReply({
    required int revision,
    required ValueChanged<ReplyVisibility> record,
    required int oid,
    required int type,
    required int id,
    required String message,
    required int root,
    required int parent,
    required int ctime,
    required List pictures,
    required int mid,
    bool isManual = false,
    required bool biliSendCommAntifraud,
    required sourceId,
  }) async {
    final l10n = Get.context!.l10n;
    // biliSendCommAntifraud
    if (Platform.isAndroid && biliSendCommAntifraud) {
      try {
        final cookieString = Accounts.main.cookieJar
            .toJson()
            .entries
            .map((i) => '${i.key}=${i.value}')
            .join(';');
        PiliAndroidHelper.biliSendCommAntifraud(
          0,
          oid,
          type,
          id,
          root,
          parent,
          ctime,
          message,
          pictures,
          sourceId,
          mid,
          cookieString,
        );
      } catch (e) {
        if (kDebugMode) debugPrint('biliSendCommAntifraud: $e');
      }
      return;
    }

    // CommAntifraud
    if (!isManual) {
      await Future.pause(const Duration(seconds: 8));
    }
    if (revision != Accounts.mainRevision.value) return;
    void showReplyCheckResult(String message, {bool isBan = false}) {
      final theme = ThemeUtils.theme;
      void openAppeal() {
        String? uri;
        switch (type) {
          case 1:
            uri = IdUtils.av2bv(oid);
          case 17:
            uri = 'https://www.bilibili.com/opus/$oid';
        }
        if (uri != null) {
          Utils.copyText(uri);
        }
        Get.toNamed(
          '/webview',
          parameters: {
            'url':
                'https://www.bilibili.com/h5/comment/appeal?${ThemeUtils.themeUrl(theme.isDark)}',
          },
        );
      }

      _showResult(message, onAppeal: isBan ? openAppeal : null);
    }

    // root reply
    if (root == 0) {
      // no cookie check
      final res = await ReplyHttp.replyList(
        isLogin: false,
        oid: oid,
        nextOffset: '',
        type: type,
        sort: ReplySortType.time.index,
        page: 1,
      );

      if (revision != Accounts.mainRevision.value) return;
      if (res case Error(:final errMsg)) {
        final message = l10n.replyMainListError(errMsg ?? '');
        _showResult(message);
        return;
      } else if (res case Success(:final response)) {
        final index =
            response.replies?.indexWhere((item) => item.rpid == id) ?? -1;
        if (index != -1) {
          // found
          record(.visible);
          showReplyCheckResult(l10n.replyCheckNormal(message));
        } else {
          // not found

          // cookie check
          final res1 = await ReplyHttp.replyReplyList(
            isLogin: true,
            oid: oid,
            root: id,
            pageNum: 1,
            type: type,
          );

          if (revision != Accounts.mainRevision.value) return;
          if (res1 is Error) {
            // not found
            showReplyCheckResult(
              l10n.replyCheckNotFound(message),
              isBan: true,
            );
          } else {
            // found

            // no cookie check
            final res2 = await ReplyHttp.replyReplyList(
              isLogin: false,
              oid: oid,
              root: id,
              pageNum: 1,
              type: type,
              isCheck: true,
            );

            if (revision != Accounts.mainRevision.value) return;
            if (res2 is Error) {
              if (res2.errMsg?.startsWith('12022') == true) record(.restricted);
              // not found
              showReplyCheckResult(
                res2.errMsg?.startsWith('12022') == true
                    ? l10n.replyCheckShadowBanned(message)
                    : l10n.replyCheckInvisible(res2.errMsg ?? '', message),
                isBan: true,
              );
            } else {
              // found
              if (res2.data.root?.rpid == id) {
                record(isManual ? .visible : .restricted);
              }
              showReplyCheckResult(
                isManual
                    ? l10n.replyCheckNormal(message)
                    : l10n.replyCheckSuspicious(
                        'https://api.bilibili.com/x/v2/reply/reply?oid=$oid&pn=1&ps=20&root=$id&type=$type',
                        message,
                      ),
              );
            }
          }
        }
      }
    } else {
      for (int i = 1; ; i++) {
        final res3 = await ReplyHttp.replyReplyList(
          isLogin: false,
          oid: oid,
          root: root,
          pageNum: i,
          type: type,
          isCheck: true,
        );
        if (revision != Accounts.mainRevision.value) return;
        if (res3 is Error) {
          _showResult(l10n.replyMainListError(res3.errMsg ?? ''));
          return;
        } else {
          final data = res3.data;
          if (data.replies.isNullOrEmpty) {
            break;
          }
          int index = data.replies!.indexWhere((item) => item.rpid == id);
          if (index == -1) {
            // not found
          } else {
            // found
            record(.visible);
            showReplyCheckResult(l10n.replyCheckNormal(message));
            return;
          }
        }
      }

      for (int i = 1; ; i++) {
        final res4 = await ReplyHttp.replyReplyList(
          isLogin: true,
          oid: oid,
          root: root,
          pageNum: i,
          type: type,
          isCheck: true,
        );
        if (revision != Accounts.mainRevision.value) return;
        if (res4 is Error) {
          _showResult(l10n.replyMainListError(res4.errMsg ?? ''));
          return;
        } else {
          final data = res4.data;
          if (data.replies.isNullOrEmpty) {
            break;
          }
          int index = data.replies!.indexWhere((item) => item.rpid == id);
          if (index == -1) {
            // not found
          } else {
            // found
            record(.restricted);
            showReplyCheckResult(
              l10n.replyCheckShadowBanned(message),
              isBan: true,
            );
            return;
          }
        }
      }

      record(.missing);
      showReplyCheckResult(
        l10n.replyCheckInvisibleSimple(message),
        isBan: true,
      );
    }
  }
}
