part of 'lua_surface.dart';

Color _ink(Object? raw, Color fallback) {
  if (raw is! String || raw.length != 7 || !raw.startsWith('#')) {
    return fallback;
  }
  final rgb = int.tryParse(raw.substring(1), radix: 16);
  if (rgb == null || rgb < 0) return fallback;
  return Color(0xff000000 | rgb);
}

/// Accept a single bounded, non-interlaced PNG. Strip all optional metadata
/// except palettes and transparency before invoking the platform decoder.
Uint8List? _png(Object? data) {
  if (data is! String || data.length > 65536) return null;
  late final Uint8List bytes;
  try {
    bytes = base64Decode(data);
  } on FormatException {
    return null;
  }
  if (bytes.length < 45 || bytes.length > 49152) return null;
  final header = ByteData.sublistView(bytes);
  if (header.getUint32(0) != 0x89504e47 || header.getUint32(4) != 0x0d0a1a0a) {
    return null;
  }
  final clean = BytesBuilder(copy: false)
    ..add(Uint8List.sublistView(bytes, 0, 8));
  var hasData = false;
  var pos = 8;
  while (pos + 12 <= bytes.length) {
    final size = header.getUint32(pos);
    final end = pos + size + 12;
    if (end > bytes.length) return null;
    final kind = String.fromCharCodes(bytes, pos + 4, pos + 8);
    if (pos == 8 && kind != 'IHDR') return null;
    switch (kind) {
      case 'IHDR':
        if (pos != 8 || size != 13 || bytes[pos + 20] != 0) return null;
        final width = header.getUint32(pos + 8);
        final height = header.getUint32(pos + 12);
        if (width < 1 || height < 1 || width > 512 || height > 512) return null;
      case 'IDAT':
        hasData = true;
      case 'IEND':
        if (!hasData || size != 0 || end != bytes.length) return null;
        return (clean..add(Uint8List.sublistView(bytes, pos, end))).takeBytes();
      case 'PLTE' || 'tRNS':
        break;
      case 'acTL' || 'fcTL' || 'fdAT':
        return null;
      default:
        if (bytes[pos + 4] & 32 == 0) return null;
        pos = end;
        continue;
    }
    clean.add(Uint8List.sublistView(bytes, pos, end));
    pos = end;
  }
  return null;
}

Widget _image(Map raw) => _LuaImage(raw: raw);

class _LuaImage extends StatefulWidget {
  const _LuaImage({required this.raw});
  final Map raw;

  @override
  State<_LuaImage> createState() => _LuaImageState();
}

class _LuaImageState extends State<_LuaImage> {
  late Uint8List? _bytes = _png(widget.raw['data']);

  @override
  void didUpdateWidget(_LuaImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.raw['data'] != widget.raw['data']) {
      _bytes = _png(widget.raw['data']);
    }
  }

  @override
  Widget build(BuildContext context) {
    final raw = widget.raw;
    final payload = _bytes;
    if (payload == null) return const SizedBox.shrink();
    return ClipRRect(
      borderRadius: BorderRadius.circular(_number(raw['radius'], 0, 256, 0)),
      child: Image.memory(
        payload,
        width: _number(raw['width'], 1, 512, 160),
        height: _number(raw['height'], 1, 512, 160),
        fit: raw['fit'] == 'cover' ? BoxFit.cover : BoxFit.contain,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      ),
    );
  }
}

extension on _LuaRenderer {
  Widget _graphics(Map raw) {
    final chart = raw['type'] == 'chart';
    final data = raw[chart ? 'values' : 'commands'];
    if (data is! List || data.isEmpty || _draws <= 0) {
      return const SizedBox.shrink();
    }
    final count = math.min(math.min(data.length, _draws), 128);
    _draws -= count;
    final width = _number(raw['width'], 24, 1024, 360);
    final height = _number(raw['height'], 24, 512, 160);
    final color = _ink(raw['color'], colors.primary);
    return ClipRect(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(width, height),
          painter: _LuaPainter(
            data: data.take(count).toList(growable: false),
            chart: chart,
            bars: raw['kind'] == 'bar',
            color: color,
            grid: colors.outlineVariant,
          ),
        ),
      ),
    );
  }
}

class _LuaPainter extends CustomPainter {
  _LuaPainter({
    required this.data,
    required this.color,
    required this.grid,
    required this.chart,
    required this.bars,
  });
  final List data;
  final Color color, grid;
  final bool chart, bars;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    if (chart) return _chart(canvas, size);
    final brush = Paint()..strokeCap = StrokeCap.round;
    for (final cmd in data.whereType<Map>()) {
      double x(String k) => _number(cmd[k], 0, 1, 0) * size.width;
      double y(String k) => _number(cmd[k], 0, 1, 0) * size.height;
      final origin = Offset(x('x'), y('y'));
      brush
        ..style = cmd['fill'] == false
            ? PaintingStyle.stroke
            : PaintingStyle.fill
        ..strokeWidth = _number(cmd['stroke'], 0.5, 24, 2)
        ..color = _ink(cmd['color'], color);
      switch (cmd['op']) {
        case 'rect':
          canvas.drawRect(origin & Size(x('width'), y('height')), brush);
        case 'circle':
          canvas.drawCircle(
            origin,
            _number(cmd['radius'], 0, 1, .05) * size.shortestSide,
            brush,
          );
        case 'line':
          canvas.drawLine(origin, Offset(x('x2'), y('y2')), brush);
      }
    }
  }

  void _chart(Canvas canvas, Size size) {
    final values = [
      for (final n in data)
        if (n is num && n.isFinite) _number(n, -1e12, 1e12, 0),
    ];
    if (values.isEmpty) return;
    final low = math.min(0.0, values.reduce(math.min));
    final high = math.max(0.0, values.reduce(math.max));
    final span = high == low ? 1.0 : high - low;
    final rect = (Offset.zero & size).deflate(
      math.min(4, size.shortestSide / 4),
    );
    double y(double v) => rect.bottom - rect.height * ((v - low) / span);
    final step = rect.width / values.length;
    final baseline = y(0);
    final paint = Paint()..color = grid;
    canvas.drawLine(
      Offset(rect.left, baseline),
      Offset(rect.right, baseline),
      paint,
    );
    paint
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    Offset? previous;
    for (var i = 0; i < values.length; i++) {
      final point = Offset(rect.left + (i + .5) * step, y(values[i]));
      if (bars) {
        canvas.drawRect(
          Rect.fromPoints(
            Offset(point.dx - step * .33, baseline),
            Offset(point.dx + step * .33, point.dy),
          ),
          paint,
        );
      } else {
        if (previous != null) canvas.drawLine(previous, point, paint);
        if (step > 6) canvas.drawCircle(point, 2.8, paint);
        previous = point;
      }
    }
  }

  @override
  bool shouldRepaint(_LuaPainter oldDelegate) =>
      data != oldDelegate.data ||
      color != oldDelegate.color ||
      grid != oldDelegate.grid ||
      chart != oldDelegate.chart ||
      bars != oldDelegate.bars;
}
