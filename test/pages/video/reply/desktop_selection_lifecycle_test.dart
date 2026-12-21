import 'package:ex_piliplus/common/widgets/image_viewer/loading_indicator.dart'
    as gallery;
import 'package:ex_piliplus/common/widgets/text_more/rich_text_more.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// A retained list child can rebuild without being laid out in that frame.
class _Deferred extends SingleChildRenderObjectWidget {
  const _Deferred({required this.hidden, required super.child});
  final bool hidden;
  @override
  _Box createRenderObject(BuildContext context) => _Box()..hidden = hidden;
  @override
  void updateRenderObject(BuildContext context, _Box renderObject) {
    renderObject
      ..hidden = hidden
      ..markNeedsLayout();
  }
}

class _Box extends RenderProxyBox {
  bool hidden = false;
  @override
  void performLayout() {
    if (!hidden) return super.performLayout();
    size = constraints.smallest;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!hidden) super.paint(context, offset);
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (!hidden) super.visitChildrenForSemantics(visitor);
  }
}

void main() {
  testWidgets('deferred comment only joins selection after layout', (
    tester,
  ) async {
    Widget body(bool hidden, String text) => MaterialApp(
      home: Scaffold(
        body: SelectionArea(
          child: Column(
            children: [
              const Text('first'),
              _Deferred(
                hidden: hidden,
                child: RichTextMore(
                  text: TextSpan(text: text),
                  primary: Colors.red,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpWidget(body(false, 'initial'));
    await tester.pumpWidget(body(true, 'replacement'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(body(false, 'replacement'));
    await tester.pump();
    expect(
      tester.renderObject<RenderParagraph>(find.byType(RichTextMore)).registrar,
      isNotNull,
    );
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
  testWidgets('image viewer progress has direction and updates', (
    tester,
  ) async {
    Widget view(double progress) =>
        Center(child: gallery.LoadingIndicator(size: 40, progress: progress));
    await tester.pumpWidget(view(.4));
    expect(
      tester.getSemantics(find.byType(gallery.LoadingIndicator)).value,
      '40',
    );
    await tester.pumpWidget(view(.7));
    expect(
      tester.getSemantics(find.byType(gallery.LoadingIndicator)).value,
      '70',
    );
  });
}
