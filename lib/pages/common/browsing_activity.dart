import 'package:flutter/widgets.dart';

/// Optional polling and prefetching stop when a route is covered, a retained
/// tab is offstage or the application is backgrounded. Playback is unaffected.
class BrowsingActivity extends StatefulWidget {
  const BrowsingActivity({super.key, required this.builder});

  final Widget Function(BuildContext context, bool active) builder;

  @override
  State<BrowsingActivity> createState() => _BrowsingActivityState();
}

class _BrowsingActivityState extends State<BrowsingActivity>
    with WidgetsBindingObserver {
  late bool _foreground = _visible(WidgetsBinding.instance.lifecycleState);

  static bool _visible(AppLifecycleState? state) =>
      state == null || state == AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = _visible(state);
    if (_foreground != foreground) setState(() => _foreground = foreground);
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    _foreground &&
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) != false,
  );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
