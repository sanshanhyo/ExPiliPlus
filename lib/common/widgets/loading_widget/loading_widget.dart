import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:material_ui/material_ui.dart';

const Widget m3eLoading = Center(child: GlassMotion.dots());

const Widget linearLoading = SliverToBoxAdapter(
  child: Center(child: GlassMotion.dots()),
);

const Widget scrollableError = CustomScrollView(slivers: [HttpError()]);

Widget scrollErrorWidget({
  String? errMsg,
  VoidCallback? onReload,
  ScrollController? controller,
}) => CustomScrollView(
  controller: controller,
  slivers: [
    HttpError(
      errMsg: errMsg,
      onReload: onReload,
    ),
  ],
);
