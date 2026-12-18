part of 'view.dart';

Widget buildDmChart(
  Color color,
  List<double> dmTrend,
  VideoDetailController videoDetailController, [
  double offset = 0,
]) {
  return IgnorePointer(
    child: Container(
      height: 12,
      margin: EdgeInsets.only(
        bottom:
            videoDetailController.viewPointList.isNotEmpty &&
                videoDetailController.showVP.value
            ? 19.25 + offset
            : 4.25 + offset,
      ),
      child: LineChart(
        LineChartData(
          titlesData: const FlTitlesData(show: false),
          lineTouchData: const LineTouchData(enabled: false),
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          minX: 0,
          maxX: (dmTrend.length - 1).toDouble(),
          minY: 0,
          maxY: dmTrend.max,
          lineBarsData: [
            LineChartBarData(
              spots: List.generate(
                dmTrend.length,
                (index) => FlSpot(
                  index.toDouble(),
                  dmTrend[index],
                ),
              ),
              isCurved: true,
              barWidth: 1,
              color: color,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                color: color.withValues(alpha: 0.4),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

const _kBarMargin = 20.0;

Widget buildSeekPreviewWidget(
  PlPlayerController plPlayerController,
  double maxWidth,
  double maxHeight,
  ValueGetter<bool> isMounted, {
  ValueGetter<double>? hoverBottom,
}) {
  return Obx(
    () {
      if (!plPlayerController.showPreview.value) {
        return const SizedBox.shrink();
      }

      try {
        final data = plPlayerController.videoShot!.data;

        final double scale = PlatformUtils.isDesktop
            ? maxHeight > maxWidth
                  ? 3
                  : 4
            : plPlayerController.isFullScreen.value &&
                  !plPlayerController.isVertical
            ? 4
            : 3;
        double height = 27 * scale;
        final bottom = hoverBottom?.call() ?? 80;
        final compatHeight = maxHeight - math.max(140, bottom + 25);
        if (compatHeight > 50) {
          height = math.min(height, compatHeight);
        }

        final int imgXLen = data.imgXLen;
        final int totalPerImage = data.totalPerImage;
        double imgXSize = data.imgXSize;
        double imgYSize = data.imgYSize;

        return Obx(
          () {
            final index = plPlayerController.previewIndex.value!;
            int pageIndex = (index ~/ totalPerImage).clamp(
              0,
              data.image.length - 1,
            );
            int align = index % totalPerImage;
            int x = align % imgXLen;
            int y = align ~/ imgXLen;
            final url = data.image[pageIndex];

            final dx = plPlayerController.hoverDx;
            final hovering = dx != null;
            final position = hovering
                ? DurationUtils.formatDuration(
                    plPlayerController.seekPosition.value,
                  )
                : null;

            final maxPreviewWidth = math.max(1.0, maxWidth - 2 * _kBarMargin);
            final aspect = imgXSize > 0 && imgYSize > 0
                ? imgXSize / imgYSize
                : 16 / 9;
            final previewHeight = hovering
                ? math.max(1.0, math.min(height, maxPreviewWidth / aspect))
                : height;
            final child = ClipRRect(
              borderRadius: Style.mdRadius,
              child: VideoShotImage(
                url: url,
                x: x,
                y: y,
                imgXSize: imgXSize,
                imgYSize: imgYSize,
                height: previewHeight,
                imageCache: plPlayerController.previewCache,
                onSetSize: (xSize, ySize) => data
                  ..imgXSize = imgXSize = xSize
                  ..imgYSize = imgYSize = ySize,
                isMounted: isMounted,
                position: position,
              ),
            );

            if (hovering) {
              final width = previewHeight * aspect;
              final leftMin = math.min(_kBarMargin, maxWidth / 2);
              final left = clampDouble(
                dx - width / 2 + _kBarMargin,
                leftMin,
                math.max(leftMin, maxWidth - width - _kBarMargin),
              );

              return Positioned(
                left: left,
                bottom: bottom,
                child: IgnorePointer(child: child),
              );
            }
            return Center(child: child);
          },
        );
      } catch (e) {
        if (kDebugMode) rethrow;
        return const SizedBox.shrink();
      }
    },
  );
}

const double _triangleHeight = 5.6;

class _DanmakuTip extends SingleChildRenderObjectWidget {
  const _DanmakuTip({this.offset = 0, super.child});

  final double offset;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderDanmakuTip(offset: offset);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderDanmakuTip renderObject,
  ) {
    renderObject.offset = offset;
  }
}

class _RenderDanmakuTip extends RenderProxyBox {
  _RenderDanmakuTip({
    required this._offset,
  });

  double _offset;
  double get offset => _offset;
  set offset(double value) {
    if (_offset == value) return;
    _offset = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final paint = Paint()
      ..color = const Color(0xB3000000)
      ..style = .fill;

    final radius = size.height / 2;
    const triangleBase = _triangleHeight * 2 / 3;

    final triangleCenterX = (size.width / 2 + _offset).clamp(
      radius + triangleBase,
      size.width - radius - triangleBase,
    );
    final path = Path()
      // triangle (exceed)
      ..moveTo(triangleCenterX - triangleBase, 0)
      ..lineTo(triangleCenterX, -_triangleHeight)
      ..lineTo(triangleCenterX + triangleBase, 0)
      // top
      ..lineTo(size.width - radius, 0)
      // right
      ..arcToPoint(
        Offset(size.width - radius, size.height),
        radius: Radius.circular(radius),
      )
      // bottom
      ..lineTo(radius, size.height)
      // left
      ..arcToPoint(
        Offset(radius, 0),
        radius: Radius.circular(radius),
      )
      ..close();

    context.canvas
      ..save()
      ..translate(offset.dx, offset.dy)
      ..drawPath(path, paint)
      ..drawPath(
        path,
        paint
          ..color = const Color(0x7EFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.25,
      )
      ..restore();

    super.paint(context, offset);
  }
}

class _VideoTime extends LeafRenderObjectWidget {
  const _VideoTime({
    required this.position,
    required this.duration,
  });

  final String position;
  final String duration;

  static final double _fontSize = PlatformUtils.isDesktop ? 12 : 10;

  @override
  _RenderVideoTime createRenderObject(BuildContext context) => _RenderVideoTime(
    fontSize: MediaQuery.textScalerOf(context).scale(_fontSize),
    position: position,
    duration: duration,
  );

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderVideoTime renderObject,
  ) {
    renderObject
      ..position = position
      ..duration = duration;
  }
}

class _RenderVideoTime extends RenderBox {
  _RenderVideoTime({
    required this._fontSize,
    required this._position,
    required this._duration,
  });

  final double _fontSize;

  String _duration;
  set duration(String value) {
    if (_duration == value) return;
    _duration = value;
    final paragraph = _buildParagraph(_durationColor, _duration, _fontSize);
    if (paragraph.maxIntrinsicWidth != _cache?.maxIntrinsicWidth) {
      markNeedsLayout();
    } else {
      markNeedsSemanticsUpdate();
    }
    _cache?.dispose();
    _cache = paragraph;
  }

  String _position;
  set position(String value) {
    _position = value;
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  static const _positionColor = Colors.white;
  static const _durationColor = Color(0xFFD0D0D0);

  ui.Paragraph? _cache;

  static ui.Paragraph _buildParagraph(
    Color color,
    String time,
    double fontSize,
  ) {
    final builder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              fontSize: fontSize,
              height: 1.4,
              fontFamily: 'Monospace',
            ),
          )
          ..pushStyle(
            ui.TextStyle(
              color: color,
              fontSize: fontSize,
              height: 1.4,
              fontFamily: 'Monospace',
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          )
          ..addText(time);
    return builder.build()
      ..layout(const ui.ParagraphConstraints(width: .infinity));
  }

  @override
  ui.Size computeDryLayout(covariant BoxConstraints constraints) {
    final paragraph = _cache ??= _buildParagraph(
      _durationColor,
      _duration,
      _fontSize,
    );
    return Size(paragraph.maxIntrinsicWidth, paragraph.height * 2);
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..textDirection = .ltr
      ..label = 'position:$_position\nduration:$_duration';
  }

  @override
  void performLayout() {
    size = computeDryLayout(constraints);
  }

  @override
  void paint(PaintingContext context, ui.Offset offset) {
    final para = _buildParagraph(_positionColor, _position, _fontSize);
    context.canvas
      ..drawParagraph(
        para,
        Offset(
          offset.dx + _cache!.maxIntrinsicWidth - para.maxIntrinsicWidth,
          offset.dy,
        ),
      )
      ..drawParagraph(_cache!, Offset(offset.dx, offset.dy + para.height));
    para.dispose();
  }

  @override
  void dispose() {
    _cache?.dispose();
    _cache = null;
    super.dispose();
  }

  @override
  bool get isRepaintBoundary => true;
}
