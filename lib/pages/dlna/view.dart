import 'dart:async';
import 'dart:io' show Platform;

import 'package:ex_piliplus/common/widgets/loading_widget/http_error.dart';
import 'package:ex_piliplus/common/widgets/loading_widget/loading_widget.dart';
import 'package:ex_piliplus/common/widgets/view_sliver_safe_area.dart';
import 'package:ex_piliplus/utils/device_utils.dart';
import 'package:ex_piliplus/utils/dlna_utils.dart';
import 'package:ex_piliplus/utils/permission_handler.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:dlna_dart/dlna.dart';
import 'package:dlna_dart/xmlParser.dart' show TransportInfoParser;
import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

class DLNAPage extends StatefulWidget {
  const DLNAPage({super.key, this.url, this.title});
  final String? url, title;

  @override
  State<DLNAPage> createState() => _DLNAPageState();
}

class _DLNAPageState extends State<DLNAPage> {
  final _searcher = DLNAManager();
  final Map<String, DLNADevice> _deviceList = {};
  late final _url = widget.url ?? Get.parameters['url']!;
  late final _title = widget.url == null
      ? Get.parameters['title']
      : widget.title;

  Timer? _timer, _poll;
  bool _paused = false, _inFlight = false, _polling = false;
  int _epoch = 0;

  Future<void> _checkPlayback() async {
    final device = _lastDevice;
    if (!mounted || _polling || _inFlight || device == null) return;
    final token = _epoch;
    _polling = true;
    try {
      final state = TransportInfoParser(await device.getTransportInfo())
          .CurrentTransportState;
      if (!mounted || token != _epoch || device != _lastDevice) return;
      if (state == 'STOPPED' || state == 'NO_MEDIA_PRESENT') {
        setState(_clearDevice);
      } else if (state == 'PLAYING' || state == 'PAUSED_PLAYBACK') {
        if (_paused != (state == 'PAUSED_PLAYBACK')) {
          setState(() => _paused = state == 'PAUSED_PLAYBACK');
        }
      }
    } catch (_) {
      // Some TVs do not implement GetTransportInfo. Keep the command state.
    } finally {
      _polling = false;
    }
  }

  void _clearDevice() {
    _poll?.cancel();
    _lastDevice = null;
    _lastDeviceKey = null;
    _paused = false;
  }

  Future<void> _dispatch(Future<void> Function() command) async {
    if (_inFlight) return;
    _epoch++;
    setState(() => _inFlight = true);
    try {
      await command();
    } catch (_) {
      if (mounted) SmartDialog.showToast(context.l10n.castFailed);
    } finally {
      if (mounted) setState(() => _inFlight = false);
    }
  }

  Future<void> _cast(String key, DLNADevice device) => _dispatch(() async {
    normalizeLegacyDlnaControlUrls(device);
    if (_lastDeviceKey == key) return;
    if (_lastDevice != null && !_paused) {
      await _lastDevice!.pause();
      if (!mounted) return;
      _paused = true;
    }
    await device.setUrl(_url, title: _title ?? '');
    if (!mounted) return;
    await device.play();
    if (!mounted) return;
    _clearDevice();
    _lastDevice = device;
    _lastDeviceKey = key;
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _checkPlayback());
  });

  bool _isSearching = false;
  PermissionStatus? _permissionStatus;
  String? _searchError;
  DLNADevice? _lastDevice;
  String? _lastDeviceKey;

  @override
  void initState() {
    super.initState();
    _onSearch(isInit: true);
  }

  Future<void> _onSearch({bool isInit = false}) async {
    if (_isSearching) return;
    _isSearching = true;
    _permissionStatus = null;
    _searchError = null;
    if (!isInit && mounted) {
      if (widget.url == null) _lastDevice = null;
      _deviceList.removeWhere(
        (key, _) => widget.url == null || key != _lastDeviceKey,
      );
      setState(() {});
    }
    try {
      // PiliPlus targets API 37; older systems do not require this permission.
      if (Platform.isAndroid && DeviceUtils.sdkInt >= 37) {
        final status = await Permission.accessLocalNetwork.request();
        if (!mounted) return;
        _permissionStatus = status;
        if (!status.isGranted) return;
      }
      final deviceManager = await _searcher.start();
      if (!mounted) return;
      _timer = Timer(const Duration(seconds: 20), _searcher.stop);
      await for (final deviceList in deviceManager.devices.stream) {
        if (mounted) {
          _deviceList.addAll(deviceList);
          setState(() {});
        }
      }
    } catch (_) {
      _searchError = '搜索设备失败，请检查网络后重试';
    } finally {
      _timer?.cancel();
      _timer = null;
      _searcher.stop();
      if (mounted) {
        setState(() {
          _isSearching = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _timer?.cancel();
    _timer = null;
    _searcher.stop();
    _lastDevice = null;
    _lastDeviceKey = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    if (widget.url != null) {
      final l = context.l10n;
      return FractionallySizedBox(
        heightFactor: MediaQuery.sizeOf(context).height < 480 ? .95 : .68,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                child: Row(
                  children: [
                    CloseButton(onPressed: () => Navigator.pop(context)),
                    Expanded(
                      child: Text(
                        l.playerCast,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: l.commonRefresh,
                      onPressed: _isSearching || _inFlight ? null : _onSearch,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
              ),
              if (_inFlight || _isSearching) const GlassMotion.dots(size: 32),
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      sliver: _buildBody(colorScheme),
                    ),
                  ],
                ),
              ),
              if (_lastDevice case final device?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Row(
                    children: [
                      IconButton.filledTonal(
                        tooltip: _paused ? l.commonPlay : l.commonPause,
                        onPressed: _inFlight
                            ? null
                            : () => _dispatch(() async {
                                if (_paused) {
                                  await device.play();
                                } else {
                                  await device.pause();
                                }
                                _paused = !_paused;
                              }),
                        icon: Icon(
                          _paused
                              ? Icons.play_arrow_rounded
                              : Icons.pause_rounded,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: _inFlight
                              ? null
                              : () => _dispatch(() async {
                                  await device.stop();
                                  _clearDevice();
                                }),
                          icon: const Icon(Icons.cast_connected_rounded),
                          label: Text(l.castDisconnect),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: Text(context.l10n.playerCast),
        actions: [
          IconButton(
            tooltip: context.l10n.commonSearch,
            onPressed: _onSearch,
            icon: const Icon(Icons.refresh),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          if (_isSearching) linearLoading,
          ViewSliverSafeArea(sliver: _buildBody(colorScheme)),
        ],
      ),
    );
  }

  Widget _buildBody(ColorScheme colorScheme) {
    if (!_isSearching && _deviceList.isEmpty) {
      if (_permissionStatus case final status? when !status.isGranted) {
        final permanentlyDenied = status.isPermanentlyDenied;
        return HttpError(
          errMsg: permanentlyDenied
              ? '局域网权限未授权，请在系统设置中允许附近的设备，返回后点击搜索'
              : '需要局域网权限才能搜索投屏设备',
          btnText: permanentlyDenied ? '前往设置' : '授予权限',
          onReload: permanentlyDenied ? openAppSettings : _onSearch,
        );
      }
      return HttpError(
        errMsg: _searchError ?? context.l10n.castNoDevices,
        onReload: _onSearch,
      );
    }
    if (_deviceList.isNotEmpty) {
      final keys = _deviceList.keys.toList();
      return SliverList.builder(
        itemCount: keys.length,
        itemBuilder: (context, index) {
          final key = keys[index];
          final device = _deviceList[key]!;
          final isCurr = key == _lastDeviceKey;
          if (widget.url != null) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Material(
                color: isCurr
                    ? colorScheme.primaryContainer
                    : colorScheme.surfaceContainerLow,
                clipBehavior: Clip.antiAlias,
                borderRadius: BorderRadius.circular(18),
                child: ListTile(
                  minTileHeight: 64,
                  leading: Icon(
                    isCurr ? Icons.cast_connected : Icons.tv_rounded,
                  ),
                  title: Text(device.info.friendlyName),
                  trailing: isCurr ? const Icon(Icons.check_rounded) : null,
                  onTap: _inFlight || isCurr ? null : () => _cast(key, device),
                ),
              ),
            );
          }
          return ListTile(
            title: Text(
              device.info.friendlyName,
              style: isCurr ? TextStyle(color: colorScheme.primary) : null,
            ),
            subtitle: Text(key),
            onTap: () async {
              if (isCurr) return;
              normalizeLegacyDlnaControlUrls(device);
              _lastDevice?.pause();
              _lastDevice = device;
              _lastDeviceKey = key;
              setState(() {});
              await device.setUrl(_url, title: _title ?? '');
              await device.play();
            },
          );
        },
      );
    }
    return const SliverToBoxAdapter();
  }
}
