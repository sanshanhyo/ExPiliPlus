import 'dart:async';

import 'package:ex_piliplus/models/common/member/archive_order_type_app.dart';
import 'package:ex_piliplus/pages/member_video/controller.dart';
import 'package:flutter/foundation.dart';

/// A section keeps one independent feed per order, including its own cursor,
/// playback context and in-flight pagination. GetX owns the feed lifetimes.
class MobileUploadOrders extends ChangeNotifier {
  MobileUploadOrders(this.visible, this._create, {required this.onFailure})
    : selected = visible.order {
    _feeds[selected] = visible;
  }

  final Map<ArchiveOrderTypeApp, MemberVideoCtr> _feeds = {};
  final MemberVideoCtr Function(ArchiveOrderTypeApp) _create;
  final VoidCallback onFailure;
  ArchiveOrderTypeApp selected;
  MemberVideoCtr visible;
  bool showLoading = false;
  Timer? _timer;
  int _generation = 0;

  Future<void> select(ArchiveOrderTypeApp order) async {
    if (order == selected) return;
    final generation = ++_generation;
    _timer?.cancel();
    showLoading = false;
    selected = order;
    final target = _feeds.putIfAbsent(order, () => _create(order));
    if (target == visible || target.loadingState.value.isSuccess) {
      visible = target;
      notifyListeners();
      return;
    }
    _timer = Timer(const Duration(milliseconds: 250), () {
      showLoading = true;
      notifyListeners();
    });
    notifyListeners();
    await target.ensureFirstPage();
    // Late results stay cached but can never take over a newer selection.
    if (generation != _generation) return;
    _timer?.cancel();
    showLoading = false;
    final succeeded = target.loadingState.value.isSuccess;
    if (succeeded) {
      visible = target;
    } else {
      selected = visible.order;
    }
    notifyListeners();
    if (!succeeded) onFailure();
  }

  @override
  void dispose() {
    ++_generation;
    _timer?.cancel();
    super.dispose();
  }
}
