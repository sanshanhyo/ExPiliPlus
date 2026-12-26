import 'dart:io';

import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/models/common/image_preview_type.dart';
import 'package:ex_piliplus/models/dynamics/result.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/feed_back.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:material_ui/material_ui.dart';

class ComposeImageGrid extends StatelessWidget {
  const ComposeImageGrid({
    super.key,
    required this.images,
    required this.limit,
    required this.add,
    required this.remove,
    required this.crop,
    required this.onMove,
    required this.progress,
    required this.retry,
  });
  final List<PicModel> images;
  final int limit;
  final VoidCallback add;
  final ValueChanged<PicModel> crop, remove, retry;
  final void Function(int from, int to) onMove;
  final Map<PicModel, double> progress;

  @override
  Widget build(BuildContext context) {
    if (images.isEmpty) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        GridView.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 6,
            mainAxisSpacing: 6,
          ),
          primary: false,
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: images.length + (images.length < limit ? 1 : 0),
          itemBuilder: (context, index) {
            if (index == images.length) {
              return Material(
                color: colors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: add,
                  child: Icon(Icons.add, color: colors.primary),
                ),
              );
            }
            final photo = images[index];
            return LayoutBuilder(
              key: ObjectKey(photo),
              builder: (context, box) {
                final side = box.maxWidth;
                const radius = BorderRadius.all(Radius.circular(14));
                Widget preview() => ClipRRect(
                  borderRadius: radius,
                  child: switch (photo) {
                    FilePicModel file => Image.file(
                      File(file.path),
                      fit: BoxFit.cover,
                      width: side,
                      height: side,
                      cacheWidth:
                          (side * MediaQuery.devicePixelRatioOf(context))
                              .ceil(),
                      errorBuilder: (_, _, _) => const Center(
                        child: Icon(Icons.broken_image_outlined),
                      ),
                    ),
                    OpusPicModel remote => NetworkImgLayer(
                      src: remote.url ?? remote.src,
                      width: side,
                      height: side,
                      borderRadius: radius,
                    ),
                  },
                );
                Widget action(
                  IconData icon,
                  String tooltip,
                  VoidCallback onTap,
                ) => IconButton(
                  tooltip: tooltip,
                  style: IconButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.black54,
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(29, 29),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  iconSize: 17,
                  icon: Icon(icon),
                  onPressed: onTap,
                );
                final value = progress[photo];
                return DragTarget<PicModel>(
                  onWillAcceptWithDetails: (details) =>
                      details.data != photo && images.contains(details.data),
                  onAcceptWithDetails: (details) {
                    final source = images.indexOf(details.data);
                    if (source >= 0) onMove(source, index);
                  },
                  builder: (context, candidates, rejected) => AnimatedScale(
                    scale: candidates.isEmpty ? 1 : .9,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 110),
                    child: LongPressDraggable<PicModel>(
                      data: photo,
                      hapticFeedbackOnStart: false,
                      onDragStarted: feedBack,
                      feedback: Material(
                        elevation: 9,
                        borderRadius: radius,
                        child: SizedBox.square(
                          dimension: side,
                          child: preview(),
                        ),
                      ),
                      childWhenDragging: Opacity(
                        opacity: .22,
                        child: preview(),
                      ),
                      child: ClipRRect(
                        borderRadius: radius,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            GestureDetector(
                              onTap: () => PageUtils.imageView(
                                initialPage: index,
                                imgList: [
                                  for (final item in images)
                                    switch (item) {
                                      FilePicModel file => SourceModel(
                                        url: file.path,
                                        sourceType: .fileImage,
                                      ),
                                      OpusPicModel remote => SourceModel(
                                        url: remote.url ?? remote.src ?? '',
                                      ),
                                    },
                                ],
                              ),
                              child: preview(),
                            ),
                            Positioned(
                              top: 4,
                              right: 4,
                              child: action(
                                Icons.close,
                                context.l10n.commonDelete,
                                () => remove(photo),
                              ),
                            ),
                            Positioned(
                              bottom: 4,
                              left: 4,
                              child: action(
                                Icons.crop_rounded,
                                context.l10n.favoriteCrop,
                                () => crop(photo),
                              ),
                            ),
                            if (value != null && value < 0)
                              Center(
                                child: action(
                                  Icons.refresh,
                                  context.l10n.commonTapToRetry,
                                  () => retry(photo),
                                ),
                              )
                            else if (value != null && value < 1)
                              Positioned(
                                bottom: 0,
                                left: 0,
                                right: 0,
                                child: GlassProgress(value: value),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            '${images.length}/$limit',
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ),
      ],
    );
  }
}
