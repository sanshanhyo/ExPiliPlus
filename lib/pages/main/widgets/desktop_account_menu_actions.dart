import 'dart:async';

import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/desktop_side_panel.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/http/user.dart';
import 'package:ex_piliplus/models/user/info.dart';
import 'package:ex_piliplus/models/user/stat.dart';
import 'package:ex_piliplus/pages/download/download/view.dart';
import 'package:ex_piliplus/pages/fan/view.dart';
import 'package:ex_piliplus/pages/fav/view.dart';
import 'package:ex_piliplus/pages/follow/view.dart';
import 'package:ex_piliplus/pages/history/view.dart';
import 'package:ex_piliplus/pages/later/widgets/desktop_watch_later_panel.dart';
import 'package:ex_piliplus/pages/login/controller.dart';
import 'package:ex_piliplus/pages/mine/controller.dart';
import 'package:ex_piliplus/pages/my_reply/view.dart';
import 'package:ex_piliplus/pages/subscription/view.dart';
import 'package:ex_piliplus/services/account_service.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/accounts/account.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

enum DesktopAccountMenuAction {
  subscription,
  favorites,
  offline,
  watchLater,
  history,
  comments,
  incognito,
  theme,
  prediction,
  settings,
  switchAccount,
}

abstract final class DesktopAccountMenuActions {
  static void invoke(
    BuildContext anchorContext,
    DesktopAccountMenuAction action,
  ) {
    switch (action) {
      case .subscription:
        _openPanel(
          anchorContext,
          '/subscriptionPanel',
          (_) => const SubPage(),
          requiresLogin: true,
        );
      case .favorites:
        _openPanel(
          anchorContext,
          '/favPanel',
          (_) => const FavPage(),
          requiresLogin: true,
        );
      case .offline:
        _openPanel(
          anchorContext,
          '/downloadPanel',
          (_) => const DownloadPage(),
        );
      case .watchLater:
        unawaited(showDesktopWatchLaterPanel(anchorContext));
      case .history:
        _openPanel(
          anchorContext,
          '/historyPanel',
          (_) => const HistoryPage(),
          requiresLogin: true,
        );
      case .comments:
        _openPanel(anchorContext, '/myReplyPanel', (_) => const MyReply());
      case .incognito:
        MineController.onChangeAnonymity(anchorContext);
      case .theme:
        Get.toNamed('/colorSetting');
      case .prediction:
        Get.toNamed('/prediction');
      case .settings:
        Get.toNamed('/setting', preventDuplicates: false);
      case .switchAccount:
        LoginPageController.switchAccountDialog(anchorContext);
    }
  }

  static void _openPanel(
    BuildContext context,
    String routeName,
    WidgetBuilder builder, {
    bool requiresLogin = false,
  }) {
    if (requiresLogin && !Accounts.main.isLogin) {
      Get.toNamed('/loginPage');
      return;
    }
    unawaited(
      showDesktopSidePanel(context, routeName: routeName, builder: builder),
    );
  }
}

class DesktopAccountIncognitoState extends StatelessWidget {
  const DesktopAccountIncognitoState({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final enabled = MineController.anonymity.value;
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      toggled: enabled,
      child: AnimatedContainer(
        duration: DesktopMotion.durationOf(context),
        curve: DesktopMotion.curve,
        width: 28,
        height: 16,
        alignment: enabled ? Alignment.centerRight : Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          color: enabled ? colors.primary : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: enabled ? colors.primary : colors.outlineVariant,
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: enabled ? colors.onPrimary : colors.onSurfaceVariant,
            shape: BoxShape.circle,
          ),
          child: const SizedBox.square(dimension: 9),
        ),
      ),
    );
  });
}

class DesktopAccountThemeState extends StatelessWidget {
  const DesktopAccountThemeState({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.primary,
        shape: BoxShape.circle,
        border: Border.all(color: colors.outlineVariant),
      ),
      child: const SizedBox.square(dimension: 14),
    );
  }
}

class DesktopAccountMenuHeader extends StatefulWidget {
  const DesktopAccountMenuHeader({super.key, required this.onDismiss});

  final VoidCallback onDismiss;

  @override
  State<DesktopAccountMenuHeader> createState() =>
      _DesktopAccountMenuHeaderState();
}

class _DesktopAccountMenuHeaderState extends State<DesktopAccountMenuHeader> {
  final _accountService = Get.find<AccountService>();
  late final StreamSubscription<bool> _accountChanges;
  late Account _account;
  var _requestId = 0;
  var _fetchingProfile = false;
  UserInfoData? _profile;
  var _stats = const UserStat();

  @override
  void initState() {
    super.initState();
    _loadAccount();
    _accountChanges = _accountService.isLogin.listen((_) {
      if (!identical(_account, Accounts.main)) {
        setState(_loadAccount);
      }
    });
  }

  void _loadAccount() {
    final account = _account = Accounts.main;
    final requestId = ++_requestId;
    final cached = Pref.userInfoCache;
    _profile = account.isLogin && cached?.mid == account.mid ? cached : null;
    _stats = const UserStat();
    _fetchingProfile = account.isLogin;
    if (account.isLogin) {
      unawaited(_loadProfile(account, requestId));
      unawaited(_loadStats(account, requestId));
    }
  }

  bool _isCurrent(Account account, int requestId) =>
      mounted && requestId == _requestId && identical(account, Accounts.main);

  Future<void> _loadProfile(Account account, int requestId) async {
    UserInfoData? response;
    try {
      response = (await UserHttp.userInfo(account: account)).dataOrNull;
    } catch (_) {
      // Keep the matching cached profile available if the refresh fails.
    }
    if (!_isCurrent(account, requestId)) return;

    final profile = response;
    final refreshSucceeded =
        profile?.isLogin == true && profile?.mid == account.mid;
    setState(() {
      _fetchingProfile = false;
      if (refreshSucceeded) _profile = profile;
    });
    if (refreshSucceeded && profile != null) {
      if (profile != Pref.userInfoCache) {
        await GStorage.userInfo.put('userInfoCache', profile);
      }
      if (_isCurrent(account, requestId)) {
        _accountService
          ..face.value = profile.face ?? ''
          ..isLogin.value = true;
      }
    }
  }

  Future<void> _loadStats(Account account, int requestId) async {
    try {
      final stats = (await UserHttp.userStatOwner(account: account)).dataOrNull;
      if (_isCurrent(account, requestId) && stats != null) {
        setState(() => _stats = stats);
      }
    } catch (_) {
      // An unavailable count does not prevent opening the related list.
    }
  }

  void _openProfile() {
    final account = Accounts.main;
    widget.onDismiss();
    if (account.isLogin) {
      Get.toNamed('/member', parameters: {'mid': '${account.mid}'});
    } else {
      Get.toNamed('/loginPage');
    }
  }

  void _openContacts(String routeName, Widget Function(int mid) buildPage) {
    final account = Accounts.main;
    widget.onDismiss();
    if (account.isLogin) {
      unawaited(
        showDesktopSidePanel(
          context,
          routeName: routeName,
          builder: (_) => buildPage(account.mid),
        ),
      );
    } else {
      Get.toNamed('/loginPage');
    }
  }

  @override
  void dispose() {
    unawaited(_accountChanges.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final level = _profile?.levelInfo?.currentLevel;
    final progress = _levelProgress(_profile?.levelInfo);
    final name =
        _profile?.uname ??
        (_account.isLogin
            ? _fetchingProfile
                  ? l10n.commonLoading
                  : l10n.navigationMe
            : l10n.accountTapToSignIn);
    return Row(
      spacing: 2,
      children: [
        Expanded(
          child: Tooltip(
            message: name,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: _openProfile,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
                child: Row(
                  spacing: 8,
                  children: [
                    NetworkImgLayer(
                      src: _profile?.face,
                      type: .avatar,
                      width: 38,
                      height: 38,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            name,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (level != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Lv.$level',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                          if (progress != null) ...[
                            const SizedBox(height: 5),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 112),
                              child: LinearProgressIndicator(
                                semanticsLabel: l10n.mineXp,
                                value: progress,
                                minHeight: 3,
                                borderRadius: BorderRadius.circular(3),
                                backgroundColor: colors.outlineVariant,
                                stopIndicatorColor: Colors.transparent,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (_account.isLogin) ...[
          _ContactCount(
            label: l10n.mineFollowing,
            count: _stats.following,
            onTap: () => _openContacts(
              '/followPanel',
              (mid) => FollowPage(mid: mid),
            ),
          ),
          _ContactCount(
            label: l10n.mineFollowers,
            count: _stats.follower,
            onTap: () => _openContacts(
              '/fanPanel',
              (mid) => FansPage(mid: mid),
            ),
          ),
        ],
      ],
    );
  }

  double? _levelProgress(LevelInfo? level) {
    final number = level?.currentLevel;
    final experience = level?.currentExp;
    final nextLevel = level?.nextExp;
    final start = level?.currentMin ?? 0;
    if (number == null ||
        number >= 6 ||
        experience == null ||
        nextLevel == null ||
        nextLevel <= start) {
      return null;
    }
    return ((experience - start) / (nextLevel - start)).clamp(0.0, 1.0);
  }
}

class _ContactCount extends StatelessWidget {
  const _ContactCount({
    required this.label,
    required this.count,
    required this.onTap,
  });

  final String label;
  final int? count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = count?.toString() ?? '–';
    return Tooltip(
      message: '$label $value',
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, maxWidth: 61),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 2,
              children: [
                Text(
                  value,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
