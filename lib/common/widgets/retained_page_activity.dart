import 'package:material_ui/material_ui.dart';

/// Keep cached page state, but do not tick its animations off screen.
/// Both pages stay live while the user is between destinations.
class RetainedPageActivity extends StatefulWidget {
  const RetainedPageActivity.page({
    super.key,
    required PageController controller,
    required this.index,
    required this.child,
  }) : _pages = controller,
       _tabs = null;

  const RetainedPageActivity.tab({
    super.key,
    required TabController controller,
    required this.index,
    required this.child,
  }) : _tabs = controller,
       _pages = null;

  final PageController? _pages;
  final TabController? _tabs;
  final int index;
  final Widget child;

  @override
  State<RetainedPageActivity> createState() => _RetainedPageActivityState();
}

class _RetainedPageActivityState extends State<RetainedPageActivity> {
  late Listenable _progress;
  late bool _visible;

  bool get _onScreen {
    final index = widget.index;
    if (widget._tabs case final tabs?) {
      // Non-adjacent TabBarView jumps temporarily swap the source page
      // with a neighbour, so the intermediate indices aren't visible.
      if (tabs.indexIsChanging) {
        return index == tabs.index || index == tabs.previousIndex;
      }
      return ((tabs.animation?.value ?? tabs.index.toDouble()) - index).abs() <
          1;
    }
    final pages = widget._pages!;
    final page =
        pages.positions.length == 1 && pages.position.hasContentDimensions
        ? pages.page
        : null;
    return ((page ?? pages.initialPage) - index).abs() < 1;
  }

  void _connect() {
    _visible = _onScreen;
    final tabs = widget._tabs;
    // TabController notifies at the start and end of animateTo; its
    // animation also reports partially visible pages during a swipe.
    _progress = tabs == null
        ? widget._pages!
        : Listenable.merge([tabs, tabs.animation]);
    _progress.addListener(_update);
  }

  void _update() {
    final visible = _onScreen;
    if (visible != _visible) setState(() => _visible = visible);
  }

  @override
  void initState() {
    super.initState();
    _connect();
  }

  @override
  void didUpdateWidget(RetainedPageActivity old) {
    super.didUpdateWidget(old);
    if (old._pages != widget._pages || old._tabs != widget._tabs) {
      _progress.removeListener(_update);
      _connect();
    } else {
      _visible = _onScreen;
    }
  }

  @override
  void dispose() {
    _progress.removeListener(_update);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      TickerMode(enabled: _visible, child: widget.child);
}
