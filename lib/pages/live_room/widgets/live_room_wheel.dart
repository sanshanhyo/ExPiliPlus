import 'package:ex_piliplus/http/live.dart';
import 'package:ex_piliplus/models/dynamics/up.dart';
import 'package:ex_piliplus/models_new/live/live_follow/data.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/author_wheel.dart';
import 'package:ex_piliplus/pages/dynamics/widgets/author_wheel_motion.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:ex_piliplus/utils/storage_key.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// Keep the wheel overlay above the route edge recognizer, but only accept
/// touches inside the actual chat viewport. The video keeps its own gestures.
class LiveRoomWheel extends StatefulWidget {
  const LiveRoomWheel({
    super.key,
    required this.roomId,
    required this.child,
    this.enabled = true,
  });

  final int roomId;
  final Widget child;
  final bool enabled;

  @override
  State<LiveRoomWheel> createState() => _LiveRoomWheelState();
}

class _LiveRoomWheelState extends State<LiveRoomWheel> {
  final _portal = OverlayPortalController()..show();
  final _viewport = GlobalKey();
  late final _changes = GStorage.setting.watch(
    key: SettingBoxKey.liveRoomWheel,
  );

  bool _insideChat(Offset position) {
    final box = _viewport.currentContext?.findRenderObject();
    return box is RenderBox &&
        box.attached &&
        box.hasSize &&
        box.size.contains(box.globalToLocal(position));
  }

  @override
  Widget build(BuildContext context) => OverlayPortal(
    controller: _portal,
    overlayChildBuilder: (context) {
      if (!widget.enabled ||
          ModalRoute.isCurrentOf(context) == false ||
          MediaQuery.orientationOf(context) != Orientation.portrait ||
          MediaQuery.viewInsetsOf(context).bottom > 0) {
        return const SizedBox.shrink();
      }
      return Positioned.fill(
        child: StreamBuilder(
          stream: _changes,
          builder: (_, _) => ValueListenableBuilder(
            valueListenable: Accounts.mainRevision,
            builder: (_, revision, _) {
              if (!Pref.liveRoomWheel || !Accounts.main.isLogin) {
                return const SizedBox.shrink();
              }
              return LiveRoomWheelGesture(
                key: ValueKey(revision),
                roomId: widget.roomId,
                allowStart: _insideChat,
                request: (page) async =>
                    (await LiveHttp.liveFollow(page)).dataOrNull,
                onRoom: (id) {
                  if (!mounted ||
                      !widget.enabled ||
                      ModalRoute.of(this.context)?.isCurrent != true ||
                      revision != Accounts.mainRevision.value ||
                      !Pref.liveRoomWheel) {
                    return;
                  }
                  Get.offNamed(
                    '/liveRoom',
                    arguments: id,
                    preventDuplicates: false,
                  );
                },
              );
            },
          ),
        ),
      );
    },
    child: KeyedSubtree(key: _viewport, child: widget.child),
  );
}

/// Only online room metadata is loaded here. Source selection and playback
/// remain owned by LiveRoomController after the user releases the gesture.
class LiveRoomWheelGesture extends StatefulWidget {
  const LiveRoomWheelGesture({
    super.key,
    required this.roomId,
    required this.allowStart,
    required this.request,
    required this.onRoom,
    this.pulse,
  });

  final int roomId;
  final bool Function(Offset position) allowStart;
  final Future<LiveFollowData?> Function(int page) request;
  final ValueChanged<int> onRoom;
  final ValueChanged<WheelPulse>? pulse;

  @override
  State<LiveRoomWheelGesture> createState() => _LiveRoomWheelGestureState();
}

class _Room extends UpItem {
  _Room({
    required int roomId,
    required super.uname,
    required super.face,
    required this.title,
  }) : super(mid: roomId);
  final String? title;
}

class _LiveRoomWheelGestureState extends State<LiveRoomWheelGesture> {
  final _rooms = <_Room>[];
  final _ids = <int>{};
  int _page = 1;
  bool _done = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading || _done) return;
    _loading = true;
    try {
      do {
        final data = await widget.request(_page);
        if (!mounted || data == null) return;
        final before = _rooms.length;
        for (final item in data.list ?? const []) {
          final id = item.roomid;
          if (id == null || id < 1 || !_ids.add(id)) continue;
          _rooms.add(
            _Room(
              roomId: id,
              uname: item.uname?.isNotEmpty == true ? item.uname : '$id',
              face: item.face?.isNotEmpty == true ? item.face : item.roomCover,
              title: item.title,
            ),
          );
        }
        _done =
            _rooms.length == before ||
            (data.totalPage != null && _page >= data.totalPage!) ||
            (data.liveCount != null && _rooms.length >= data.liveCount!) ||
            (data.totalPage == null &&
                data.liveCount == null &&
                _rooms.length - before < (data.pageSize ?? 9));
        _page++;
        if (_rooms.length != before) setState(() {});
      } while (!_done && _rooms.length < 2);
    } catch (_) {
      // The chat stays usable when the follow endpoint is unavailable.
    } finally {
      _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_rooms.isEmpty ||
        (_rooms.length == 1 && _ids.contains(widget.roomId))) {
      return const SizedBox.shrink();
    }
    return AuthorWheel(
      pulse: widget.pulse,
      allowStart: widget.allowStart,
      subtitle: (item) => (item as _Room).title,
      loadMore: _load,
      data: (_) => (
        authors: List<UpItem>.of(_rooms),
        selected: widget.roomId,
        live: Set<int>.of(_ids),
      ),
      select: (item, _) {
        if (item.mid != widget.roomId) widget.onRoom(item.mid);
      },
      child: const SizedBox.shrink(),
    );
  }
}
