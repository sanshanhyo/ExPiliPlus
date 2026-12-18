import 'dart:async' show Timer;

import 'package:battery_plus/battery_plus.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:ex_piliplus/common/widgets/marquee.dart';
import 'package:ex_piliplus/plugin/pl_player/controller.dart';
import 'package:ex_piliplus/services/network_type_service.dart';
import 'package:ex_piliplus/utils/platform_utils.dart';
import 'package:ex_piliplus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

mixin TimeBatteryMixin<T extends StatefulWidget> on State<T> {
  PlPlayerController get plPlayerController;
  late final titleKey = GlobalKey();
  ContextSingleTicker? provider;
  ContextSingleTicker get effectiveProvider => provider ??= ContextSingleTicker(
    context,
    autoStart: () =>
        plPlayerController.showControls.value &&
        !plPlayerController.controlsLock.value,
  );

  bool get isPortrait;
  bool get isFullScreen;
  bool get horizontalScreen;

  Timer? _clock;
  RxString now = ''.obs;

  static final _format = DateFormat('HH:mm');

  @override
  void dispose() {
    stopClock();
    super.dispose();
  }

  void startClock() {
    if (!_showCurrTime) return;
    if (_clock == null) {
      now.value = _format.format(DateTime.now());
      _clock ??= Timer.periodic(const Duration(seconds: 1), (Timer t) {
        if (!mounted) {
          stopClock();
          return;
        }
        now.value = _format.format(DateTime.now());
      });
    }
  }

  void stopClock() {
    _clock?.cancel();
    _clock = null;
  }

  bool _showCurrTime = false;
  void showCurrTimeIfNeeded(bool isFullScreen) {
    _showCurrTime = !isPortrait && (isFullScreen || !horizontalScreen);
    if (!_showCurrTime) {
      stopClock();
    }
  }

  late final _battery = Battery();
  late final RxnInt _batteryLevel = RxnInt();
  late final _showBatteryLevel = Pref.showBatteryLevel;
  void getBatteryLevelIfNeeded() {
    if (!_showCurrTime || !_showBatteryLevel) return;
    EasyThrottle.throttle(
      'getBatteryLevel$hashCode',
      const Duration(seconds: 30),
      () async {
        try {
          _batteryLevel.value = await _battery.batteryLevel;
        } catch (_) {}
      },
    );
  }

  List<Widget>? get timeBatteryWidgets {
    if (_showCurrTime) {
      return [
        if (_showBatteryLevel) ...[
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Obx(
                () {
                  final batteryLevel = _batteryLevel.value;
                  if (batteryLevel == null) {
                    return const SizedBox.shrink();
                  }
                  return Text(
                    '$batteryLevel%',
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  );
                },
              ),
              if (PlatformUtils.isMobile && Pref.showNetworkType)
                Obx(
                  () => Text(
                    NetworkTypeService.label(NetworkTypeService.current.value),
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 10),
        ],
        if (!_showBatteryLevel &&
            PlatformUtils.isMobile &&
            Pref.showNetworkType)
          Obx(
            () => Text(
              NetworkTypeService.label(NetworkTypeService.current.value),
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
        if (!_showBatteryLevel &&
            PlatformUtils.isMobile &&
            Pref.showNetworkType)
          const SizedBox(width: 10),
        Obx(
          () => Text(
            now.value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
            ),
          ),
        ),
      ];
    }
    return null;
  }
}
