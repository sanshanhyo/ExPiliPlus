import 'dart:async';
import 'dart:io';

import 'package:yuri/router/mobile_page_route.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:yuri/common/widgets/glass_motion.dart';
import 'package:yuri/common/widgets/glass_surface.dart';
import 'package:yuri/models_new/download/bili_download_entry_info.dart';
import 'package:yuri/pages/download/downloading/view.dart';
import 'package:yuri/services/download/download_service.dart';
import 'package:yuri/utils/extension/l10n_ext.dart';
import 'package:yuri/utils/extension/num_ext.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// The disk meter represents *all* device usage, not just this app's completed
/// downloads. If disk stats aren't available, show only the known media size.
class DownloadStorageCard extends StatefulWidget {
  const DownloadStorageCard({
    super.key,
    required this.bytes,
    required this.revision,
  });

  final int bytes;
  final int revision;

  @override
  State<DownloadStorageCard> createState() => _DownloadStorageCardState();
}

class _DownloadStorageCardState extends State<DownloadStorageCard> {
  late var _space = _readSpace();

  @override
  void didUpdateWidget(DownloadStorageCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) _space = _readSpace();
  }

  Future<(int, int)?> _readSpace() async {
    if (!Platform.isAndroid && !Platform.isIOS) return null;
    try {
      final device = await DeviceInfoPlugin().deviceInfo;
      final free = device.data['freeDiskSize'];
      final total = device.data['totalDiskSize'];
      if (free is int &&
          total is int &&
          total > 0 &&
          free >= 0 &&
          free <= total) {
        return (free, total);
      }
    } catch (_) {
      // Disk statistics are informational; offline playback must still work.
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
      child: GlassSurface(
        padding: const EdgeInsets.all(16),
        child: FutureBuilder<(int, int)?>(
          future: _space,
          builder: (context, snapshot) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.offline_pin_outlined,
                    color: colors.primary,
                    size: 21,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      zh ? '已缓存视频' : 'Saved videos',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Flexible(
                    child: Text(
                      widget.bytes.formatSize,
                      style: Theme.of(context).textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              if (snapshot.data case (final free, final total)) ...[
                const SizedBox(height: 14),
                GlassProgress(value: (total - free) / total, height: 6),
                const SizedBox(height: 8),
                Text(
                  zh
                      ? '设备可用 ${free.formatSize}  /  ${total.formatSize}'
                      : 'Device free ${free.formatSize}  /  ${total.formatSize}',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: colors.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class DownloadQueuePreview extends StatelessWidget {
  const DownloadQueuePreview({
    super.key,
    required this.service,
    required this.current,
    required this.count,
  });
  final DownloadService service;
  final BiliDownloadEntryInfo current;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
      child: Material(
        color: colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => MobilePageRoute.open<void>(const DownloadingPage()),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.downloadDownloadingCount(count),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: colors.onSurfaceVariant,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  current.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (current.showTitle != current.title)
                  Text(
                    current.showTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                Obx(() {
                  final active = service.curDownload.value;
                  final status = current.status;
                  final isRunning =
                      identical(active, current) && status.isDownloading;
                  final failed =
                      status.index >= DownloadStatus.failDownload.index &&
                      status.index <= DownloadStatus.failPlayUrl.index;
                  final progress = current.totalBytes > 0
                      ? (current.downloadedBytes / current.totalBytes).clamp(
                          0.0,
                          1.0,
                        )
                      : 0.0;
                  return Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              children: [
                                Text(
                                  status.localizedMessage(l10n),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: failed
                                        ? colors.error
                                        : colors.primary,
                                  ),
                                ),
                                if (current.totalBytes > 0)
                                  Text(
                                    '${(progress * 100).floor()}% ${current.downloadedBytes.formatSize}/${current.totalBytes.formatSize}',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                if (isRunning &&
                                    status == DownloadStatus.downloading)
                                  _DownloadRate(
                                    key: ValueKey(current.cid),
                                    entry: current,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 7),
                            GlassProgress(
                              value: progress,
                              color: failed ? colors.error : colors.primary,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: isRunning
                            ? l10n.commonPause
                            : failed
                            ? l10n.shareTicketRetry
                            : l10n.commonContinue,
                        icon: Icon(
                          isRunning
                              ? Icons.pause_rounded
                              : failed
                              ? Icons.refresh_rounded
                              : Icons.play_arrow_rounded,
                        ),
                        onPressed: () {
                          if (isRunning) {
                            service.cancelDownload(
                              isDelete: false,
                              downloadNext: false,
                            );
                          } else {
                            service.queueDownload(current);
                          }
                        },
                      ),
                    ],
                  );
                }),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Monotonic delta of persisted media bytes, restarting at each file boundary.
int? downloadBytesPerSecond(int previous, int current, int elapsedMs) {
  if (elapsedMs <= 0 || current < previous) return null;
  return ((current - previous) * 1000 / elapsedMs).round();
}

class _DownloadRate extends StatefulWidget {
  const _DownloadRate({required super.key, required this.entry});
  final BiliDownloadEntryInfo entry;
  @override
  State<_DownloadRate> createState() => _DownloadRateState();
}

class _DownloadRateState extends State<_DownloadRate> {
  final _elapsed = Stopwatch();
  late final Timer _timer;
  int? _rate;

  @override
  void initState() {
    super.initState();
    var previous = widget.entry.downloadedBytes;
    _elapsed.start();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final current = widget.entry.downloadedBytes;
      final rate = downloadBytesPerSecond(
        previous,
        current,
        _elapsed.elapsedMilliseconds,
      );
      _elapsed.reset();
      previous = current;
      if (_rate != rate) setState(() => _rate = rate);
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    _elapsed.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _rate == null
      ? const SizedBox.shrink()
      : Text(
          '${_rate!.formatSize}/s',
          style: Theme.of(context).textTheme.bodySmall,
        );
}
