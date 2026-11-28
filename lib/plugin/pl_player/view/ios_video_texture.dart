import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// Renders the initial iOS texture even when the Dart size event arrives late.
/// Later media loads retain the size gate because their rect may be stale.
class IosVideoTexture extends StatefulWidget {
  const IosVideoTexture({
    super.key,
    required this.controller,
    required this.isInitialSource,
    required this.audioOnly,
    this.aspectRatio,
  });

  final VideoController controller;
  final bool isInitialSource;
  final bool audioOnly;
  final double? aspectRatio;

  @override
  State<IosVideoTexture> createState() => _IosVideoTextureState();
}

class _IosVideoTextureState extends State<IosVideoTexture> {
  late StreamSubscription<(int, int)> _sizeSubscription;
  late bool _hasVideoSize;

  void _listenToSize() {
    final player = widget.controller.player;
    _hasVideoSize = player.state.width > 0 && player.state.height > 0;
    _sizeSubscription = player.stream.size.listen((size) {
      final hasVideoSize = size.$1 > 0 && size.$2 > 0;
      if (_hasVideoSize != hasVideoSize) {
        setState(() => _hasVideoSize = hasVideoSize);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _listenToSize();
  }

  @override
  void didUpdateWidget(covariant IosVideoTexture oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _sizeSubscription.cancel();
      _listenToSize();
    }
  }

  @override
  void dispose() {
    _sizeSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    return ListenableBuilder(
      listenable: Listenable.merge([controller.id, controller.rect]),
      builder: (context, _) {
        final id = controller.id.value;
        final rect = controller.rect.value;
        if (widget.audioOnly ||
            id == null ||
            id < 0 ||
            rect == null ||
            !rect.isFinite ||
            rect.width <= 1 ||
            rect.height <= 1 ||
            (!_hasVideoSize && !widget.isInitialSource)) {
          return const SizedBox.shrink();
        }
        return SizedBox(
          width:
              (widget.aspectRatio == null
                  ? rect.width
                  : rect.height * widget.aspectRatio!) /
              pixelRatio,
          height: rect.height / pixelRatio,
          child: Texture(textureId: id),
        );
      },
    );
  }
}
