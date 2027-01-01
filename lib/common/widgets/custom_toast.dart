import 'dart:async';

import 'package:yuri/common/widgets/glass_surface.dart';
import 'package:yuri/common/widgets/glass_motion.dart';
import 'package:yuri/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

class CustomToast extends StatelessWidget {
  const CustomToast(this.msg, {super.key});
  final String msg;
  static double toastOpacity = Pref.defaultToastOp;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      16,
      0,
      16,
      MediaQuery.viewPaddingOf(context).bottom + 30,
    ),
    child: Semantics(
      liveRegion: true,
      child: Opacity(
        opacity: toastOpacity.clamp(0.0, 1.0),
        child: GlassSurface(
          radius: 26,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          child: Text(
            msg,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ),
    ),
  );
}

/// Defer both mask and indicator so fast operations do not flash.
class DelayedFeedback extends StatefulWidget {
  const DelayedFeedback({super.key, required this.child});
  final Widget child;
  @override
  State<DelayedFeedback> createState() => _DelayedFeedbackState();
}

class _DelayedFeedbackState extends State<DelayedFeedback> {
  Timer? timer;
  @override
  void initState() {
    super.initState();
    timer = Timer(
      const Duration(milliseconds: 250),
      () => setState(() => timer = null),
    );
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      timer != null ? const SizedBox.shrink() : widget.child;
}

class LoadingWidget extends StatelessWidget {
  const LoadingWidget(this.msg, {super.key});
  final String msg;
  @override
  Widget build(BuildContext context) => DelayedFeedback(
    child: GlassSurface(
      radius: 30,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          const GlassMotion.dots(size: 38),
          if (msg.isNotEmpty)
            Flexible(
              child: Text(msg, style: Theme.of(context).textTheme.bodyMedium),
            ),
        ],
      ),
    ),
  );
}

class NotifyWarning extends StatelessWidget {
  const NotifyWarning(this.msg, {super.key});
  final String msg;
  @override
  Widget build(BuildContext context) => GlassSurface(
    protectContrast: true,
    level: GlassLevel.heavy,
    padding: const EdgeInsets.all(16),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        Icon(
          Icons.warning_amber_rounded,
          color: ColorScheme.of(context).primary,
        ),
        Flexible(
          child: Text(msg, style: Theme.of(context).textTheme.bodyMedium),
        ),
      ],
    ),
  );
}
