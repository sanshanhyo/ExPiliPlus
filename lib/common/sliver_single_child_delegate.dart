import 'package:flutter/widgets.dart';

class SliverSingleChildDelegate extends SliverChildDelegate {
  const SliverSingleChildDelegate({required int count, required this.child})
    : estimatedChildCount = count,
      assert(count >= 0);

  @override
  final int estimatedChildCount;
  final Widget child;

  @override
  Widget? build(BuildContext context, int index) {
    if (index < 0 || index >= estimatedChildCount) return null;
    // Keep the sliver's direct render child stable when a skeleton swaps
    // its mask on tab changes, outside a sliver layout pass.
    return RepaintBoundary(child: child);
  }

  @override
  bool shouldRebuild(covariant SliverSingleChildDelegate oldDelegate) {
    return estimatedChildCount != oldDelegate.estimatedChildCount ||
        child != oldDelegate.child;
  }
}
