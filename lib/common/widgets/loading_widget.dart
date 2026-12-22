import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class LoadingWidget extends StatelessWidget {
  const LoadingWidget({
    super.key,
    this.msg = 'loading...',
    required this.progress,
  });
  final String msg;
  final RxDouble progress;
  @override
  Widget build(BuildContext context) => GlassSurface(
    padding: const EdgeInsets.all(20),
    child: SizedBox(
      width: 270,
      child: Obx(() {
        final raw = progress.value;
        final n = raw.isFinite ? raw.clamp(0.0, 1.0) : 0.0;
        return Column(
          spacing: 14,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              spacing: 12,
              children: [
                Expanded(child: Text(msg)),
                Text('${(n * 100).floor()}%'),
              ],
            ),
            GlassProgress(value: n),
          ],
        );
      }),
    ),
  );
}
