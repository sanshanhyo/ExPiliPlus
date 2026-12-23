import 'package:ex_piliplus/common/widgets/visual_effects.dart';

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/http/user.dart';
import 'package:ex_piliplus/models/user/info.dart';
import 'package:ex_piliplus/models/user/stat.dart';
import 'package:ex_piliplus/pages/login/controller.dart';
import 'package:ex_piliplus/pages/mine/controller.dart';
import 'package:ex_piliplus/pages/main/widgets/mobile_edge_zones.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox, BoxHitTestResult;
import 'package:ex_piliplus/services/account_service.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';

enum _Section { main, tools, more }

/// One reversible timeline drives the entire surface, including edge swipes.
class MobileDrawerHost extends StatefulWidget {
  const MobileDrawerHost({super.key, required this.child, this.hasAuthorWheel});
  final bool Function()? hasAuthorWheel;
  final Widget child;

  @override
  State<MobileDrawerHost> createState() => MobileDrawerHostState();
}

class MobileDrawerHostState extends State<MobileDrawerHost>
    with TickerProviderStateMixin {
  late final _progress = AnimationController(vsync: this);
  late final _detail = AnimationController(vsync: this);
  _Section _section = .tools;
  bool? _dragOrigin;
  bool _mountedMenu = false;
  bool get isDrawerOpen => _progress.value > 0 || _progress.isAnimating;
  bool get _reduced => MediaQuery.disableAnimationsOf(context);

  Widget _edgeGate(bool shown, Widget child) => _DrawerHitGate(
    allow: (position) =>
        shown ||
        widget.hasAuthorWheel?.call() != true ||
        MobileEdgeZones.drawerZone(
          MediaQueryData.fromView(View.of(context)),
          position,
        ),
    child: child,
  );

  void _settle(double target, {double velocity = 0}) {
    final distance = (_progress.value - target).abs();
    final ms =
        ((target == 1 ? 320 : 260) *
                math.sqrt(distance) /
                (1 + velocity.abs() / 4200))
            .clamp(95, 320)
            .round();
    _progress.animateTo(
      target,
      duration: _reduced
          ? Duration.zero
          : VisualEffects.read(context).duration(ms),
      curve: Curves.easeOutCubic,
    );
  }

  void openDrawer() => _settle(1);
  void closeDrawer() => _settle(0);
  void back() {
    if (_detail.value > 0) {
      _show(.main);
    } else {
      closeDrawer();
    }
  }

  void _show(_Section section) {
    final forward = section != .main;
    if (forward) setState(() => _section = section);
    _detail.animateTo(
      forward ? 1 : 0,
      duration: _reduced
          ? Duration.zero
          : VisualEffects.read(context).duration(forward ? 260 : 210),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void initState() {
    super.initState();
    _progress.addListener(() {
      if (_progress.value > 0) _mountedMenu = true;
      if (_progress.value == 0 && _detail.value != 0) _detail.reset();
    });
  }

  @override
  void dispose() {
    _progress.dispose();
    _detail.dispose();
    super.dispose();
  }

  void _open(String path, {bool authenticated = false}) {
    closeDrawer();
    Get.toNamed(authenticated && !Accounts.main.isLogin ? '/loginPage' : path);
  }

  String _label(String simplified, String traditional, String english) {
    final locale = Localizations.localeOf(context);
    if (locale.languageCode != 'zh') return english;
    return locale.scriptCode == 'Hant' ||
            const {'TW', 'HK', 'MO'}.contains(locale.countryCode)
        ? traditional
        : simplified;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final base = dark ? Colors.black : colors.surface;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final effects = VisualEffects.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final menuWidth = math.min(380.0, width * .82);
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(child: widget.child),
        AnimatedBuilder(
          animation: _progress,
          child: Material(
            type: MaterialType.transparency,
            child: RepaintBoundary(child: SafeArea(child: _sections())),
          ),
          builder: (context, child) {
            final t = _progress.value;
            final shown = t > 0;
            // The tint already obscures most of the backdrop. Cap the
            // kernel early while retaining a gradual fade at the swipe edge.
            final sigma = math.min(10.0, 15 * t);
            return Positioned(
              top: 0,
              bottom: 0,
              left: 0,
              width: shown ? width : 20 + MediaQuery.paddingOf(context).left,
              child: _edgeGate(
                shown,
                GestureDetector(
                  excludeFromSemantics: true,
                  behavior: shown
                      ? HitTestBehavior.opaque
                      : HitTestBehavior.translucent,
                  onHorizontalDragStart: (_) {
                    _dragOrigin = _progress.value > .5;
                    _progress.stop();
                  },
                  onHorizontalDragUpdate: (d) {
                    _progress.value += d.delta.dx / menuWidth;
                  },
                  onHorizontalDragEnd: (d) {
                    _dragOrigin = null;
                    final v = d.velocity.pixelsPerSecond.dx;
                    final open = v.abs() > 370 ? v > 0 : _progress.value > .5;
                    _settle(open ? 1 : 0, velocity: v);
                  },
                  onHorizontalDragCancel: () {
                    final origin = _dragOrigin;
                    _dragOrigin = null;
                    if (origin != null) _settle(origin ? 1 : 0);
                  },
                  child: !_mountedMenu
                      ? null
                      : OverflowBox(
                          alignment: Alignment.centerLeft,
                          minWidth: width,
                          maxWidth: width,
                          child: Offstage(
                            offstage: !shown,
                            child: ExcludeFocus(
                              excluding: !shown,
                              child: TickerMode(
                                enabled: shown,
                                child: BlockSemantics(
                                  child: ClipRect(
                                    child: BackdropFilter(
                                      enabled: shown && effects.blur,
                                      filter: ImageFilter.blur(
                                        sigmaX: sigma,
                                        sigmaY: sigma,
                                      ),
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.centerLeft,
                                            end: Alignment.centerRight,
                                            stops: const [0, .48, .83, 1],
                                            colors: [
                                              (dark
                                                      ? const Color(
                                                          0xff1c1c1e,
                                                        )
                                                      : colors
                                                            .surfaceContainerLow)
                                                  .withValues(
                                                    alpha:
                                                        effects.opacity(.96) *
                                                        t,
                                                  ),
                                              base.withValues(
                                                alpha: effects.opacity(.88) * t,
                                              ),
                                              base.withValues(
                                                alpha: effects.opacity(.75) * t,
                                              ),
                                              base.withValues(
                                                alpha: effects.opacity(.59) * t,
                                              ),
                                            ],
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            SizedBox(
                                              width: menuWidth,
                                              child: Transform.translate(
                                                offset: Offset(
                                                  reduced
                                                      ? 0
                                                      : -menuWidth *
                                                            .26 *
                                                            (1 - t),
                                                  0,
                                                ),
                                                child: Opacity(
                                                  opacity: t,
                                                  child: child,
                                                ),
                                              ),
                                            ),
                                            Expanded(
                                              child: Semantics(
                                                label: MaterialLocalizations.of(
                                                  context,
                                                ).modalBarrierDismissLabel,
                                                button: true,
                                                child: GestureDetector(
                                                  behavior:
                                                      HitTestBehavior.opaque,
                                                  onTap: closeDrawer,
                                                  child:
                                                      const SizedBox.expand(),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _sections() {
    final main = _menu(context, .main);
    final detail = _menu(context, _section);
    final reduced = _reduced;
    return AnimatedBuilder(
      animation: _detail,
      builder: (context, _) {
        final t = _detail.value;
        Widget layer(Widget page, double opacity, double offset, bool active) =>
            IgnorePointer(
              ignoring: !active,
              child: ExcludeSemantics(
                excluding: !active,
                child: FractionalTranslation(
                  translation: Offset(reduced ? 0 : offset, 0),
                  child: Opacity(opacity: opacity, child: page),
                ),
              ),
            );
        return Stack(
          fit: StackFit.expand,
          children: [
            layer(main, 1 - t, -.12 * t, t == 0),
            if (t > 0) layer(detail, t, .22 * (1 - t), t == 1),
          ],
        );
      },
    );
  }

  Widget _menu(BuildContext context, _Section section) {
    final l = context.l10n;
    final tools = _label('小工具', '小工具', 'Tools');
    final more = _label('更多功能', '更多功能', 'More features');
    final divider = Divider(
      height: 24,
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .11),
      indent: 14,
      endIndent: 14,
    );
    return CustomScrollView(
      key: ValueKey(section),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(14, 20, 8, 0),
          sliver: SliverList.list(
            children: [
              if (section == .main) ...[
                ValueListenableBuilder<int>(
                  valueListenable: Accounts.mainRevision,
                  builder: (_, revision, _) => _Profile(
                    key: ValueKey(revision),
                    onOpen: _open,
                    following: _label('正在关注', '正在關注', l.mineFollowing),
                  ),
                ),
                divider,
                _row(
                  Icons.subscriptions_outlined,
                  l.mineSubscriptions,
                  () => _open('/subscription', authenticated: true),
                ),
                _row(
                  Icons.star_border_rounded,
                  l.memberTabFavorites,
                  () => _open('/fav', authenticated: true),
                ),
                _row(
                  Icons.download_outlined,
                  l.mineDownloads,
                  () => _open('/download'),
                ),
                _row(
                  Icons.watch_later_outlined,
                  l.mineWatchLater,
                  () => _open('/later', authenticated: true),
                ),
                _row(
                  Icons.history_rounded,
                  l.mineWatchHistory,
                  () => _open('/history', authenticated: true),
                ),
                _row(
                  Icons.widgets_outlined,
                  tools,
                  () => _show(.tools),
                  trailing: const Icon(Icons.chevron_right_rounded),
                ),
                _row(
                  Icons.extension_outlined,
                  more,
                  () => _show(.more),
                  trailing: const Icon(Icons.chevron_right_rounded),
                ),
              ] else ...[
                _row(
                  Icons.arrow_back_rounded,
                  section == .tools ? tools : more,
                  () => _show(.main),
                ),
                divider,
                if (section == .tools) ...[
                  _row(
                    Icons.chat_bubble_outline_rounded,
                    l.mineCommentHistory,
                    () => _open('/myReply'),
                  ),
                  _row(
                    MdiIcons.incognito,
                    _label('无痕模式', '無痕模式', 'Incognito'),
                    () => MineController.onChangeAnonymity(context),
                    trailing: Obx(
                      () => Switch.adaptive(
                        value: MineController.anonymity.value,
                        onChanged: (_) =>
                            MineController.onChangeAnonymity(context),
                      ),
                    ),
                  ),
                  _row(
                    Icons.palette_outlined,
                    _label('主题颜色切换', '主題顏色切換', 'Theme color'),
                    () => _open('/colorSetting'),
                    trailing: CircleAvatar(
                      radius: 9,
                      backgroundColor: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ] else
                  _row(
                    Icons.query_stats_rounded,
                    _label('预测中心', '預測中心', 'Prediction Center'),
                    () => _open('/prediction'),
                  ),
              ],
            ],
          ),
        ),
        if (section == .main)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 20, 8, 2),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: FilledButton.icon(
                            onPressed: () {
                              closeDrawer();
                              LoginPageController.switchAccountDialog(context);
                            },
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 48),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                              ),
                              shape: const StadiumBorder(),
                            ),
                            icon: const Icon(
                              Icons.switch_account_outlined,
                              size: 21,
                            ),
                            label: Text(
                              l.settingsSwitchAccount,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        IconButton.filledTonal(
                          tooltip: l.settingsTitle,
                          style: IconButton.styleFrom(
                            minimumSize: const Size.square(48),
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: .10),
                            side: BorderSide(
                              color: Theme.of(context).colorScheme.onSurface
                                  .withValues(alpha: .13),
                            ),
                          ),
                          onPressed: () => _open('/setting'),
                          icon: const Icon(Icons.settings_outlined),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _row(
    IconData icon,
    String text,
    VoidCallback onTap, {
    Widget? trailing,
  }) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 14),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    minTileHeight: 55,
    horizontalTitleGap: 16,
    minLeadingWidth: 26,
    iconColor: Theme.of(context).colorScheme.onSurface,
    leading: Icon(icon, size: 24),
    title: Text(
      text,
      style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 18),
    ),
    trailing: trailing,
    onTap: onTap,
  );
}

class _Profile extends StatefulWidget {
  const _Profile({super.key, required this.onOpen, required this.following});
  final ValueChanged<String> onOpen;
  final String following;
  @override
  State<_Profile> createState() => _ProfileState();
}

class _ProfileState extends State<_Profile> {
  final _account = Accounts.main;
  UserInfoData? _profile;
  UserStat _stats = const UserStat();

  final _age = Stopwatch();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TickerMode.valuesOf(context).enabled || !_account.isLogin) return;
    if (_age.isRunning && _age.elapsed < const Duration(minutes: 1)) return;
    _age
      ..reset()
      ..start();
    final cached = Pref.userInfoCache;
    if (cached?.mid == _account.mid) _profile = cached;
    if (_profile == null) unawaited(_loadProfile());
    unawaited(_loadStats());
  }

  Future<void> _loadProfile() async {
    try {
      final data = (await UserHttp.userInfo(account: _account)).dataOrNull;
      if (mounted &&
          identical(_account, Accounts.main) &&
          data?.mid == _account.mid) {
        setState(() => _profile = data);
      }
    } catch (_) {
      // The UID and account actions remain available offline.
    }
  }

  Future<void> _loadStats() async {
    try {
      final stats = (await UserHttp.userStatOwner(account: _account))
          .dataOrNull;
      if (mounted && identical(_account, Accounts.main) && stats != null) {
        setState(() => _stats = stats);
      }
    } catch (_) {
      // Missing statistics must not disable navigation.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = context.l10n;
    final loggedIn = _account.isLogin;
    final muted = theme.colorScheme.onSurfaceVariant;
    void profile() =>
        widget.onOpen(loggedIn ? '/member?mid=${_account.mid}' : '/loginPage');
    Widget count(String label, int? value, String route) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => widget.onOpen(
          Uri(
            path: '/$route',
            queryParameters: {
              'mid': '${_account.mid}',
              if (_stats.following != null) 'following': '${_stats.following}',
              if (_stats.follower != null) 'followers': '${_stats.follower}',
            },
          ).toString(),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value?.toString() ?? '–',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                label,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ],
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InkWell(
                customBorder: const CircleBorder(),
                onTap: profile,
                child: NetworkImgLayer(
                  src: loggedIn
                      ? _profile?.face ?? Get.find<AccountService>().face.value
                      : null,
                  type: .avatar,
                  width: 62,
                  height: 62,
                ),
              ),
              if (loggedIn) ...[
                const SizedBox(width: 12),
                count(widget.following, _stats.following, 'follow'),
                count(l.mineFollowers, _stats.follower, 'fan'),
              ],
            ],
          ),
          const SizedBox(height: 14),
          InkWell(
            onTap: profile,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  loggedIn
                      ? _profile?.uname ?? l.navigationMe
                      : l.accountTapToSignIn,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (loggedIn)
                  Text(
                    'UID ${_account.mid}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: muted.withValues(alpha: .8),
                      height: 1.7,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Decline before the gesture arena, so a drag cannot switch owners midway.
class _DrawerHitGate extends SingleChildRenderObjectWidget {
  const _DrawerHitGate({required this.allow, required super.child});
  final bool Function(Offset) allow;

  @override
  _DrawerHitBox createRenderObject(BuildContext context) =>
      _DrawerHitBox(allow);

  @override
  void updateRenderObject(BuildContext context, _DrawerHitBox renderObject) {
    renderObject.allow = allow;
  }
}

class _DrawerHitBox extends RenderProxyBox {
  _DrawerHitBox(this.allow);
  bool Function(Offset) allow;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      size.contains(position) &&
      allow(localToGlobal(position)) &&
      super.hitTest(result, position: position);
}
