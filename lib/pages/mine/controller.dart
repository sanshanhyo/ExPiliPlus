import 'dart:async';

import 'package:ex_piliplus/common/widgets/custom_icon.dart';
import 'package:ex_piliplus/http/fav.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/user.dart';
import 'package:ex_piliplus/l10n/generated/app_localizations.dart';
import 'package:ex_piliplus/models/common/account_type.dart';
import 'package:ex_piliplus/models/common/later_view_type.dart';
import 'package:ex_piliplus/models/common/mine_tab_type.dart';
import 'package:ex_piliplus/models/common/theme/theme_type.dart';
import 'package:ex_piliplus/models/user/info.dart';
import 'package:ex_piliplus/models/user/stat.dart';
import 'package:ex_piliplus/models_new/fav/fav_folder/data.dart';
import 'package:ex_piliplus/models_new/fav/fav_folder/list.dart';
import 'package:ex_piliplus/models_new/history/data.dart';
import 'package:ex_piliplus/models_new/history/list.dart';
import 'package:ex_piliplus/models_new/later/data.dart';
import 'package:ex_piliplus/models_new/later/list.dart';
import 'package:ex_piliplus/models_new/sub/sub/data.dart';
import 'package:ex_piliplus/models_new/sub/sub/list.dart';
import 'package:ex_piliplus/pages/common/common_list_controller.dart';
import 'package:ex_piliplus/pages/mine/widgets/desktop_incognito_notice.dart';
import 'package:ex_piliplus/services/account_service.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/extension/scroll_controller_ext.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:ex_piliplus/utils/theme_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';

class MineController extends GetxController with AccountMixin {
  @override
  AccountService accountService = Get.find<AccountService>();

  // 用户信息 头像、昵称、lv
  final Rx<UserInfoData> userInfo = UserInfoData().obs;
  // 用户状态 动态、关注、粉丝
  final Rx<UserStat> userStat = const UserStat().obs;

  final Rx<ThemeType> themeType = Pref.themeType.obs;

  ThemeType get nextThemeType =>
      ThemeType.values[(themeType.value.index + 1) % ThemeType.values.length];

  static RxBool anonymity =
      (Accounts.account.isNotEmpty && !Accounts.heartbeat.isLogin).obs;
  static final _desktopIncognitoNotice = DesktopIncognitoNotice();
  static Account? _heartbeatBeforeDesktopIncognito;

  List<({IconData icon, String title, VoidCallback onTap})> actions(
    AppLocalizations l10n,
  ) => [
    (
      icon: CustomIcons.folderDownloadOutline,
      title: l10n.mineDownloads,
      onTap: () => Get.toNamed('/download'),
    ),
    (
      icon: CustomIcons.history,
      title: l10n.mineWatchHistory,
      onTap: () {
        if (isLogin) {
          Get.toNamed('/history');
        }
      },
    ),
    (
      icon: CustomIcons.subscriptions_outlined,
      title: l10n.mineSubscriptions,
      onTap: () {
        if (isLogin) {
          Get.toNamed('/subscription');
        }
      },
    ),
    (
      icon: CustomIcons.watch_later_outlined,
      title: l10n.mineWatchLater,
      onTap: () {
        if (isLogin) {
          Get.toNamed('/later');
        }
      },
    ),
  ];

  late final Set<MineTabType> mineTabs;
  FavCtr? favCtr;
  HistoryCtr? historyCtr;
  LaterCtr? laterCtr;
  SubCtr? subCtr;

  Iterable<MineRefreshMixin> tabCtr() sync* {
    if (favCtr != null) yield favCtr!;
    if (historyCtr != null) yield historyCtr!;
    if (laterCtr != null) yield laterCtr!;
    if (subCtr != null) yield subCtr!;
  }

  void _initTabs() {
    mineTabs = Pref.mineTabs;
    for (final tab in mineTabs) {
      switch (tab) {
        case .favorite:
          favCtr = FavCtr();
        case .history:
          historyCtr = HistoryCtr();
        case .later:
          laterCtr = LaterCtr();
        case .sub:
          subCtr = SubCtr();
      }
    }
  }

  @override
  void onInit() {
    super.onInit();
    _initTabs();
    final userInfoCache = Pref.userInfoCache;
    if (userInfoCache != null) {
      userInfo.value = userInfoCache;
      queryUserInfo();
      tabCtr().forEach((ctr) => ctr.queryData());
    }
  }

  bool get isLogin => accountService.isLogin.value;

  Future<void> queryUserInfo() async {
    final res = await UserHttp.userInfo();
    if (res case Success(:final response)) {
      if (response.isLogin == true) {
        userInfo.value = response;
        if (response != Pref.userInfoCache) {
          GStorage.userInfo.put('userInfoCache', response);
        }
        accountService
          ..face.value = response.face!
          ..isLogin.value = true;
      } else {
        _onLogoutMain();
        return;
      }
    } else {
      final errMsg = res.toString();
      SmartDialog.showToast(errMsg);
      if (errMsg == '账号未登录') {
        _onLogoutMain();
        return;
      }
    }
    queryUserStatOwner();
  }

  void _onLogoutMain() => Accounts.deleteAll({Accounts.main});

  Future<void> queryUserStatOwner() async {
    final res = await UserHttp.userStatOwner();
    if (res case Success(:final response)) {
      userStat.value = response;
    }
  }

  static void onChangeAnonymity([BuildContext? sourceContext]) {
    final context = sourceContext ?? Get.context!;
    final l10n = context.l10n;
    if (Accounts.account.isEmpty) {
      SmartDialog.showToast(l10n.accountPleaseSignIn);
      return;
    }
    final newVal = !anonymity.value;
    anonymity.value = newVal;
    if (PlatformUtils.isDesktop) {
      _changeDesktopAnonymity(context, newVal);
      return;
    }
    if (newVal) {
      SmartDialog.dismiss();
      SmartDialog.show<bool>(
        clickMaskDismiss: false,
        usePenetrate: true,
        displayTime: const Duration(seconds: 2),
        alignment: Alignment.bottomCenter,
        builder: (context) {
          final theme = Theme.of(context);
          final style = TextStyle(
            color: theme.colorScheme.onSecondaryContainer,
          );
          return ColoredBox(
            color: theme.colorScheme.secondaryContainer,
            child: Padding(
              padding: EdgeInsets.only(
                top: 15,
                left: 20,
                right: 20,
                bottom: MediaQuery.viewPaddingOf(context).bottom + 15,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Icon(MdiIcons.incognito, size: 20),
                      const SizedBox(width: 10),
                      Text(
                        l10n.mineIncognitoEntered,
                        style: theme.textTheme.titleMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.mineIncognitoDescription,

                    style: theme.textTheme.bodySmall,
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      TextButton(
                        onPressed: () {
                          SmartDialog.dismiss(result: true);
                          SmartDialog.showToast(
                            l10n.mineIncognitoPermanentSet,
                          );
                        },
                        child: Text(
                          l10n.mineIncognitoSavePermanently,
                          style: style,
                        ),
                      ),
                      const SizedBox(width: 10),
                      TextButton(
                        onPressed: () {
                          SmartDialog.dismiss();
                          SmartDialog.showToast(
                            l10n.mineIncognitoTemporarySet,
                          );
                        },
                        child: Text(
                          l10n.mineIncognitoThisSession,
                          style: style,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ).then((res) {
        if (res == false) {
          return;
        }
        res == true
            ? Accounts.set(AccountType.heartbeat, AnonymousAccount())
            : Accounts.useAnonymousHeartbeatForSession();
      });
    } else {
      Accounts.set(AccountType.heartbeat, Accounts.main);
      SmartDialog.dismiss(result: false);
      SmartDialog.show(
        clickMaskDismiss: false,
        usePenetrate: true,
        displayTime: const Duration(seconds: 1),
        alignment: Alignment.bottomCenter,
        builder: (context) {
          final theme = Theme.of(context);
          return ColoredBox(
            color: theme.colorScheme.secondaryContainer,
            child: Padding(
              padding: EdgeInsets.only(
                top: 15,
                left: 20,
                right: 20,
                bottom: MediaQuery.viewPaddingOf(context).bottom + 15,
              ),
              child: Row(
                children: [
                  const Icon(MdiIcons.incognitoOff, size: 20),
                  const SizedBox(width: 10),
                  Text(
                    l10n.mineIncognitoExited,
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
            ),
          );
        },
      );
    }
  }

  static void _changeDesktopAnonymity(BuildContext context, bool enabled) {
    if (enabled) {
      final previousHeartbeat = Accounts.heartbeat;
      final mainAccount = Accounts.main;
      _heartbeatBeforeDesktopIncognito = previousHeartbeat;
      Accounts.useAnonymousHeartbeatForSession();
      _desktopIncognitoNotice.showEntered(
        context,
        onSavePermanent: () {
          if (!anonymity.value ||
              !identical(Accounts.main, mainAccount) ||
              Accounts.heartbeat.isLogin) {
            return false;
          }
          _heartbeatBeforeDesktopIncognito = null;
          unawaited(
            Accounts.set(
              AccountType.heartbeat,
              AnonymousAccount(),
              previousAccount: previousHeartbeat,
            ),
          );
          return true;
        },
      );
      return;
    }
    final previousHeartbeat = Accounts.heartbeat.isLogin
        ? null
        : _heartbeatBeforeDesktopIncognito;
    _heartbeatBeforeDesktopIncognito = null;
    unawaited(
      Accounts.set(
        AccountType.heartbeat,
        Accounts.main,
        previousAccount: previousHeartbeat,
      ),
    );
    _desktopIncognitoNotice.showExited(context);
  }

  void onChangeTheme() {
    final newVal = nextThemeType;
    themeType.value = newVal;
    GStorage.setting.put(SettingBoxKey.themeMode, newVal.index);
    Get.changeThemeMode(ThemeUtils.themeMode = newVal.toThemeMode);
  }

  void push(String name) {
    late final mid = userInfo.value.mid;
    if (isLogin && mid != null) {
      Get.toNamed('/$name?mid=$mid');
    }
  }

  void onLogin([bool longPress = false]) {
    if (!accountService.isLogin.value || longPress) {
      Get.toNamed('/loginPage');
    } else {
      Get.toNamed('/member?mid=${userInfo.value.mid}');
    }
  }

  Future<void> onRefresh({bool isManual = true}) {
    if (!accountService.isLogin.value) {
      return Future.syncValue(null);
    }
    if (isManual) {
      queryUserInfo();
    }
    return Future.wait(
      tabCtr().map((ctr) => ctr.onRefresh(isManual: isManual)),
    );
  }

  @override
  void onChangeAccount(bool isLogin) {
    if (isLogin) {
      onRefresh();
    } else {
      userInfo.value = UserInfoData();
      userStat.value = const UserStat();
      tabCtr().forEach(
        (ctr) => ctr.loadingState.value = LoadingState.loading(),
      );
    }
  }
}

const _ps = 20;

mixin MineRefreshMixin<R, T> on CommonListController<R, T> {
  int? count;

  @override
  void checkIsEnd(int length) {
    if (count != null && length >= count!) {
      isEnd = true;
    }
  }

  @override
  Future<void> onRefresh({bool isManual = true}) {
    count = null;
    if (isManual) {
      return super.onRefresh().whenComplete(scrollController.jumpToTop);
    }
    return super.onRefresh();
  }
}

class FavCtr extends CommonListController<FavFolderData, FavFolderInfo>
    with MineRefreshMixin {
  @override
  List<FavFolderInfo>? getDataList(FavFolderData response) {
    count = response.count;
    if (response.hasMore == false) isEnd = true;
    return response.list;
  }

  @override
  Future<LoadingState<FavFolderData>> customGetData() => FavHttp.userfavFolder(
    pn: page,
    ps: _ps,
    mid: Accounts.main.mid,
  );
}

class HistoryCtr extends CommonListController<HistoryData, HistoryItemModel>
    with MineRefreshMixin {
  int? viewAt;
  int? max;

  @override
  List<HistoryItemModel>? getDataList(HistoryData response) {
    final last = response.list?.lastOrNull;
    if (last == null) {
      isEnd = true;
      max = viewAt = null;
    } else {
      isEnd = false;
      max = last.history.oid;
      viewAt = last.viewAt;
    }
    return response.list;
  }

  @override
  Future<LoadingState<HistoryData>> customGetData() => UserHttp.historyList(
    type: 'all',
    viewAt: viewAt,
    max: max,
    ps: _ps,
    account: Accounts.history,
  );

  @override
  Future<void> onRefresh({bool isManual = true}) {
    viewAt = null;
    max = null;
    return super.onRefresh(isManual: isManual);
  }
}

class LaterCtr extends CommonListController<LaterData, LaterItemModel>
    with MineRefreshMixin {
  @override
  List<LaterItemModel>? getDataList(LaterData response) {
    count = response.count;
    return response.list;
  }

  @override
  Future<LoadingState<LaterData>> customGetData() => UserHttp.seeYouLater(
    page: page,
    ps: _ps,
    viewed: LaterViewType.all.type,
  );
}

class SubCtr extends CommonListController<SubData, SubItemModel>
    with MineRefreshMixin {
  @override
  List<SubItemModel>? getDataList(SubData response) {
    count = response.count;
    if (response.hasMore == false) isEnd = true;
    return response.list;
  }

  @override
  Future<LoadingState<SubData>> customGetData() => UserHttp.userSubFolder(
    pn: page,
    ps: _ps,
    mid: Accounts.main.mid,
  );
}
