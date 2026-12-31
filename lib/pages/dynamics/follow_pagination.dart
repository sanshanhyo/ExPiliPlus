import 'package:yuri/services/lua/lua_discovery.dart';
import 'package:yuri/models/dynamics/up.dart';

/// The first request is always recent activity. In "all followed" mode it
/// does not consume a page of the actual follow list, even if it was empty.
class FollowPagination {
  FollowPagination({required this.showAll});

  final bool showAll;
  final _seen = <int>{};
  String? offset;
  int page = 1;
  bool hasNext = false;

  void reset() {
    _seen.clear();
    offset = null;
    page = 1;
    hasNext = false;
  }

  List<UpItem> accept(FollowUpModel response, {required bool first}) {
    final incoming = response.upList ?? const <UpItem>[];
    if (showAll) {
      hasNext =
          first || incoming.isNotEmpty || LuaDiscovery.removed(response) > 0;
      if (!first) page++;
      offset = '';
    } else {
      final next = response.offset;
      hasNext =
          response.hasMore == true &&
          next != null &&
          next.isNotEmpty &&
          next != offset;
      offset = next;
    }
    if (first) {
      _seen.addAll(incoming.map((item) => item.mid));
      return incoming;
    }
    return incoming.where((item) => _seen.add(item.mid)).toList();
  }
}
