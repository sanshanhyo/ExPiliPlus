import 'package:ex_piliplus/pages/audio/controller.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// The mobile player belongs to the listening session, not the full screen.
/// A named route normally releases all of its GetX bindings when popped.
class MobileAudioSession extends NavigatorObserver {
  MobileAudioSession({AudioController Function()? create})
    : _create = create ?? AudioController.new;

  static final instance = MobileAudioSession();
  final AudioController Function() _create;

  final mini = ValueNotifier<AudioController?>(null);
  final _screens = <Route<dynamic>, AudioController>{};
  AudioController? _active;
  bool _pending = false;

  AudioController acquire(Route<dynamic> route, {required bool restore}) {
    final previous = _active;
    if (restore && previous != null && !_screens.containsValue(previous)) {
      _screens[route] = previous;
      _publish();
      return previous;
    }
    _yieldPlayback();
    final controller = _create()..onStart();
    _screens[route] = _active = controller;
    _publish();
    return controller;
  }

  void detach(Route<dynamic> route) {
    final controller = _screens.remove(route);
    if (controller == null) return;
    if (controller != _active) controller.onDelete();
    _publish();
  }

  void _publish() {
    if (_pending) return;
    _pending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pending = false;
      final active = _active;
      mini.value = active != null && !_screens.containsValue(active)
          ? active
          : null;
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void restore(AudioController controller) {
    if (controller != _active || _screens.containsValue(controller)) return;
    Get.toNamed<void>(
      '/audio',
      arguments: {
        'resumeMini': true,
        'oid': controller.oid.toInt(),
        'subId': controller.subId.map((id) => id.toInt()).toList(),
        'itemType': controller.itemType,
        'from': controller.from,
        'id': controller.id.toInt(),
        'start': Duration(seconds: controller.position.value),
      },
    );
  }

  void stop(AudioController controller) {
    if (controller != _active || _screens.containsValue(controller)) return;
    _yieldPlayback();
    mini.value = null;
  }

  void _yieldPlayback() {
    final old = _active;
    if (old == null) return;
    _active = null;
    if (_screens.containsValue(old)) {
      // A full player can still be underneath a linked video or a new song.
      // Keep its queue for back navigation, but release media controls now.
      old.suspendForVideo();
    } else {
      old.onDelete();
    }
    _publish();
  }

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    final path = Uri.tryParse(topRoute.settings.name ?? '')?.path;
    if (path == '/videoV' || path == '/liveRoom') {
      _yieldPlayback();
    } else if (_screens[topRoute] case final previous?) {
      if (previous == _active) return;
      _yieldPlayback();
      _active = previous;
      previous.reclaimControls();
      _publish();
    }
  }

  void shutdown() => _yieldPlayback();
}
