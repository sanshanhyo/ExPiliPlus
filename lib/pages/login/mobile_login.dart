import 'package:ex_piliplus/common/constants.dart';
import 'package:ex_piliplus/common/widgets/glass_routes.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/pages/login/brand_mark.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:material_ui/material_ui.dart';

/// A null selection shows the brand page. Tab IDs match LoginPageController.
class MobileLogin extends StatefulWidget {
  const MobileLogin({
    super.key,
    required this.onMethod,
    required this.form,
    required this.busy,
  });
  final ValueChanged<int?> onMethod;
  final Widget Function(int index) form;
  final bool busy;

  @override
  State<MobileLogin> createState() => _MobileLoginState();
}

class _MobileLoginState extends State<MobileLogin> {
  int? _method;
  static const _order = [1, 0, 2, 3];
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _select(int? index) {
    if (widget.busy || index == _method) return;
    FocusScope.of(context).unfocus();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    widget.onMethod(index);
    setState(() => _method = index);
  }

  void _security() {
    final l = context.l10n;
    showGlassDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(l.loginTitle),
        content: Text(switch (_method) {
          0 => l.loginPasswordSecurityNotice(Constants.appName),
          1 => l.loginSmsPrivacyNotice(Constants.appName),
          3 => l.loginCookieLimit,
          _ => l.loginTrustedSourceNotice(Constants.appName),
        }),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l.commonClose),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final typing = _method != null;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : VisualEffects.of(context).duration(280);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final labels = [l.loginPasswordTab, l.loginSmsTab, l.loginQrTab, 'Cookie'];
    final compact = MediaQuery.sizeOf(context).height < 580 || keyboard;
    return PopScope(
      canPop: !typing,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _select(null);
      },
      child: Scaffold(
        backgroundColor: colors.surface,
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, -.46),
              radius: .91,
              colors: [
                colors.primary.withValues(
                  alpha: theme.brightness == Brightness.dark ? .20 : .15,
                ),
                colors.primary.withValues(alpha: 0),
              ],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      GlassSurface(
                        radius: 32,
                        level: GlassLevel.light,
                        child: IconButton(
                          key: const ValueKey('login-back'),
                          tooltip: typing ? l.commonBack : l.commonClose,
                          onPressed: widget.busy
                              ? null
                              : () {
                                  if (typing) {
                                    _select(null);
                                  } else {
                                    Navigator.maybePop(context);
                                  }
                                },
                          icon: Icon(
                            typing
                                ? Icons.arrow_back_ios_new_rounded
                                : Icons.close_rounded,
                          ),
                        ),
                      ),
                      GlassSurface(
                        radius: 32,
                        level: GlassLevel.light,
                        child: IconButton(
                          tooltip: l.settingsPrivacyTitle,
                          onPressed: widget.busy ? null : _security,
                          icon: const Icon(Icons.info_outline_rounded),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final h = box.maxHeight;
                      return SingleChildScrollView(
                        controller: _scroll,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 468),
                            child: Column(
                              children: [
                                AnimatedContainer(
                                  curve: Curves.easeInOutCubic,
                                  duration: duration,
                                  margin: EdgeInsets.only(
                                    top: typing ? (compact ? 4 : 24) : h * .12,
                                  ),
                                  width: typing
                                      ? (compact ? 38 : 68)
                                      : (compact ? 74 : 126),
                                  height: typing
                                      ? (compact ? 38 : 68)
                                      : (compact ? 74 : 126),
                                  child: const LoginBrandMark(),
                                ),
                                AnimatedSize(
                                  duration: duration,
                                  child: typing && compact
                                      ? const SizedBox.shrink()
                                      : Padding(
                                          padding: const EdgeInsets.only(
                                            top: 12,
                                          ),
                                          child: Semantics(
                                            header: true,
                                            child: AnimatedDefaultTextStyle(
                                              duration: duration,
                                              style: theme
                                                  .textTheme
                                                  .headlineMedium!
                                                  .copyWith(
                                                    color: colors.onSurface,
                                                    fontSize: typing ? 21 : 31,
                                                    fontWeight: FontWeight.w700,
                                                    letterSpacing: -.8,
                                                  ),
                                              child: const Text(
                                                Constants.appName,
                                              ),
                                            ),
                                          ),
                                        ),
                                ),
                                AnimatedContainer(
                                  duration: duration,
                                  height: typing
                                      ? (compact ? 12 : 30)
                                      : h * .12,
                                ),
                                AbsorbPointer(
                                  absorbing: widget.busy,
                                  child: TweenAnimationBuilder<double>(
                                    key: ValueKey(typing),
                                    tween: Tween(begin: 0, end: 1),
                                    duration: duration,
                                    curve: Curves.easeOutCubic,
                                    builder: (context, t, child) => Opacity(
                                      opacity: t,
                                      child: Transform.translate(
                                        offset: Offset(0, (1 - t) * 18),
                                        child: child,
                                      ),
                                    ),
                                    child: typing
                                        ? _form(labels, duration, colors)
                                        : _choices(),
                                  ),
                                ),
                                const SizedBox(height: 24),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _choices() {
    final l = context.l10n;
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        spacing: 12,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            key: const ValueKey('login-sms'),
            onPressed: () => _select(1),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 54)),
            icon: const Icon(Icons.sms_outlined),
            label: Text(l.loginWithSms, textAlign: TextAlign.center),
          ),
          GlassSurface(
            radius: 30,
            level: GlassLevel.light,
            child: TextButton.icon(
              key: const ValueKey('login-qr'),
              onPressed: () => _select(2),
              style: TextButton.styleFrom(
                foregroundColor: colors.onSurface,
                minimumSize: const Size(0, 54),
              ),
              icon: const Icon(Icons.qr_code_rounded),
              label: Text(l.loginWithQr, textAlign: TextAlign.center),
            ),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              TextButton(
                onPressed: () => _select(0),
                child: Text(l.loginWithPassword),
              ),
              TextButton(
                onPressed: () => _select(3),
                child: Text(l.loginWithCookie),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _form(List<String> labels, Duration duration, ColorScheme colors) {
    final selected = _order.indexOf(_method!);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: GlassSurface(
            radius: 28,
            level: GlassLevel.light,
            padding: const EdgeInsets.all(4),
            child: Stack(
              children: [
                Positioned.fill(
                  child: AnimatedAlign(
                    alignment: AlignmentDirectional(-1 + 2 * selected / 3, 0),
                    curve: Curves.easeOutCubic,
                    duration: duration,
                    child: FractionallySizedBox(
                      widthFactor: .25,
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: .18),
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final i in _order)
                      Expanded(
                        child: Semantics(
                          selected: i == _method,
                          button: true,
                          child: InkWell(
                            key: ValueKey('login-tab-$i'),
                            borderRadius: BorderRadius.circular(24),
                            onTap: () => _select(i),
                            child: SizedBox(
                              height: 44,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    labels[i],
                                    style: TextStyle(
                                      fontWeight: i == _method
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: i == _method
                                          ? colors.primary
                                          : colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        TweenAnimationBuilder<double>(
          key: ValueKey(_method),
          tween: Tween(begin: 0, end: 1),
          duration: duration,
          builder: (context, t, child) => Opacity(opacity: t, child: child),
          child: widget.form(_method!),
        ),
      ],
    );
  }
}
