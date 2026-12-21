import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter/rendering.dart'
    show
        Size,
        Color,
        Offset,
        TextSpan,
        TextStyle,
        InlineSpan,
        TextScaler,
        TextPainter,
        VoidCallback,
        HitTestEntry,
        RenderParagraph,
        SelectionRegistrar,
        PaintingContext,
        BoxHitTestResult,
        RenderComparison;

class RenderParagraphMore extends RenderParagraph {
  RenderParagraphMore(
    super.text, {
    super.textAlign,
    required super.textDirection,
    super.softWrap,
    super.overflow,
    // ignore: deprecated_member_use
    super.textScaleFactor,
    super.textScaler,
    super.maxLines,
    super.locale,
    super.strutStyle,
    super.textWidthBasis,
    super.textHeightBehavior,
    super.children,
    super.selectionColor,
    SelectionRegistrar? registrar,
    required this._primary,
    this._onShowMore,
  }) : _selectionTarget = registrar;

  // A kept-alive reply can change while its sliver skips layout. Flutter
  // sorts new selection fragments at frame end using their current boxes.
  // Register only after the new text has valid geometry.
  SelectionRegistrar? _selectionTarget;
  set selectionTarget(SelectionRegistrar? value) {
    if (_selectionTarget == value) return;
    _selectionTarget = value;
    registrar = null;
    if (value != null) markNeedsLayout();
  }

  Color _primary;

  VoidCallback? _onShowMore;
  set onShowMore(VoidCallback? onShowMore) {
    if (_onShowMore != onShowMore) {
      _onShowMore = onShowMore;
      _tapGestureRecognizer?.onTap = onShowMore;
    }
  }

  TapGestureRecognizer? _tapGestureRecognizer;

  TextSpan _moreTextSpan([TextStyle? style]) => TextSpan(
    style: (style ?? text.style!).copyWith(color: _primary),
    text: '查看更多',
    recognizer: _tapGestureRecognizer,
  );
  TextPainter? _morePainter;

  bool didOverflowHeight = false;

  @override
  set textScaler(TextScaler value) {
    if (textPainter.textScaler == value) {
      return;
    }
    _morePainter
      ?..textScaler = value
      ..layout();
    super.textScaler = value;
  }

  void setText(({InlineSpan text, Color primary}) params) {
    final newText = params.text;
    _primary = params.primary;
    if (_morePainter != null) {
      final textSpan = _moreTextSpan(newText.style);
      switch (_morePainter!.text!.compareTo(textSpan)) {
        case RenderComparison.paint:
          _morePainter!.text = textSpan;
        case RenderComparison.layout:
          _morePainter!
            ..text = textSpan
            ..layout();
        default:
      }
    }
    if (registrar != null &&
        text.compareTo(newText) == RenderComparison.layout) {
      registrar = null;
    }
    super.text = newText;
  }

  @override
  void performLayout() {
    super.performLayout();
    registrar = _selectionTarget;

    if (didOverflowHeight = textPainter.didExceedMaxLines) {
      if (_onShowMore != null) {
        _tapGestureRecognizer ??= TapGestureRecognizer()..onTap = _onShowMore;
      }
      _morePainter ??= TextPainter(
        text: _moreTextSpan(),
        textDirection: textDirection,
        textScaler: textScaler,
        locale: locale,
      );
      final more = _morePainter!..layout(maxWidth: constraints.maxWidth);
      // A collapsed comment may contain only very short lines. Include
      // the entire action in the hit-test bounds, even in a loose Column.
      size = Size(
        constraints.constrainWidth(
          size.width < more.width ? more.width : size.width,
        ),
        constraints.constrainHeight(size.height + more.height),
      );
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);

    if (didOverflowHeight) {
      _morePainter?.paint(
        context.canvas,
        offset + Offset(0, textPainter.height),
      );
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final more = _morePainter;
    if (didOverflowHeight &&
        _onShowMore != null &&
        more != null &&
        position.dx < more.width &&
        position.dy >= textPainter.height &&
        position.dy < textPainter.height + more.height) {
      result.add(HitTestEntry(more.text! as TextSpan));
      return true;
    }
    return super.hitTestChildren(result, position: position);
  }

  @override
  void dispose() {
    _tapGestureRecognizer?.dispose();
    _tapGestureRecognizer = null;
    _morePainter?.dispose();
    _morePainter = null;
    super.dispose();
  }
}
