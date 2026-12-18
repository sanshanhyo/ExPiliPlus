import 'dart:async' show unawaited;

import 'package:ex_piliplus/pages/main/view.dart';
import 'package:ex_piliplus/pages/onboarding/entry.dart';
import 'package:ex_piliplus/pages/onboarding/view.dart';
import 'package:ex_piliplus/services/startup_recovery.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:flutter/material.dart';

class RootPage extends StatefulWidget {
  const RootPage({super.key, this.homeBuilder});

  /// Allows the startup flow to be exercised without network or window plugins.
  final Widget Function(bool guiding)? homeBuilder;

  @override
  State<RootPage> createState() => _RootPageState();
}

class _RootPageState extends State<RootPage> {
  late bool _showOnboarding = OnboardingEntry.shouldShow;
  bool _opening = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!PlatformUtils.isDesktop ||
        !_showOnboarding ||
        _opening ||
        ModalRoute.isCurrentOf(context) != true) {
      return;
    }
    _opening = true;
    // Mount the main route first. Its controllers and route observers must
    // belong to the home page, not to the temporary setup dialog.
    final binding = WidgetsBinding.instance;
    binding
      ..deferFirstFrame()
      ..addPostFrameCallback((_) {
        // The very first image shown to the user should already contain the
        // dialog, even when the native window opens before we finish layout.
        binding.allowFirstFrame();
        if (!mounted) return;
        if (ModalRoute.isCurrentOf(context) != true) {
          _opening = false;
          return;
        }
        if (!OnboardingEntry.shouldShow) {
          _handleOnboardingFinished();
          return;
        }
        final guide = OnboardingRoute(
          settings: const RouteSettings(name: '/onboarding'),
          firstRun: true,
        );
        unawaited(Navigator.of(context).push(guide));
        unawaited(
          guide.completed.then((_) {
            if (!mounted) return;
            setState(() => _showOnboarding = false);
          }),
        );
      });
  }

  void _handleOnboardingFinished() {
    if (!mounted) return;
    setState(() => _showOnboarding = OnboardingEntry.shouldShow);
  }

  @override
  Widget build(BuildContext context) {
    final Widget page;
    if (PlatformUtils.isDesktop) {
      // Keep a single home element alive from the first frame through dismissal.
      // The pointer/focus guards also cover the frame before the route is pushed.
      page = ExcludeFocus(
        excluding: _showOnboarding,
        child: IgnorePointer(
          ignoring: _showOnboarding,
          child:
              widget.homeBuilder?.call(_showOnboarding) ??
              MainApp(deferStartupActions: _showOnboarding),
        ),
      );
    } else {
      page = _showOnboarding
          ? OnboardingPage(onFinished: _handleOnboardingFinished)
          : const MainApp();
    }
    final startup = startupRecoveryController;
    return startup == null
        ? page
        : StartupReady(controller: startup, child: page);
  }
}
