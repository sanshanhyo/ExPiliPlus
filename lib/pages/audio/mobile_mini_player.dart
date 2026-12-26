import 'package:ex_piliplus/common/widgets/glass_motion.dart';
import 'package:ex_piliplus/common/widgets/glass_surface.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/common/widgets/visual_effects.dart';
import 'package:ex_piliplus/pages/audio/audio_palette.dart';
import 'package:ex_piliplus/pages/audio/controller.dart';
import 'package:ex_piliplus/pages/audio/mobile_audio_session.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/string_ext.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// Mounted *inside* the page route. Modal sheets, dialogs, and interactive back
/// transitions naturally cover the bar without a second root overlay.
class MobileAudioDock extends StatelessWidget {
  const MobileAudioDock({super.key, this.navigation, this.child});
  final Widget? navigation;
  final Widget? child;

  static bool accepts(String? name) {
    final path = Uri.tryParse(name ?? '')?.path;
    // Root has its own slot above the navigation bar. A composer, full-screen
    // viewer or media route must never have a second bottom control surface.
    return const {
      '/home',
      '/hot',
      '/fav',
      '/favDetail',
      '/later',
      '/history',
      '/search',
      '/searchResult',
      '/dynamics',
      '/member',
      '/memberSearch',
      '/follow',
      '/fan',
      '/whisper',
      '/replyMe',
      '/atMe',
      '/likeMe',
      '/sysMsg',
      '/memberDynamics',
      '/subscription',
      '/subDetail',
      '/searchTrending',
      '/articleList',
      '/popularSeries',
      '/popularPrecious',
      '/followed',
      '/sameFollowing',
      '/download',
      '/myReply',
      '/historyStats',
      '/followSearch',
      '/laterSearch',
      '/favSearch',
      '/historySearch',
      '/dynTopicRcmd',
      '/blackListPage',
    }.contains(path);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AudioController?>(
      valueListenable: MobileAudioSession.instance.mini,
      builder: (context, controller, _) {
        final visible =
            controller != null &&
            !controller.isClosed &&
            MediaQuery.viewInsetsOf(context).bottom == 0 &&
            MediaQuery.sizeOf(context).height >= 280;
        return Column(
          mainAxisSize: child == null ? MainAxisSize.min : MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (child case final body?) Expanded(child: body),
            if (visible)
              SafeArea(
                top: false,
                bottom: navigation == null,
                minimum: EdgeInsets.fromLTRB(
                  12,
                  4,
                  12,
                  navigation == null ? 8 : 0,
                ),
                child: Align(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: _AudioStrip(
                      key: ObjectKey(controller),
                      controller: controller,
                    ),
                  ),
                ),
              ),
            ?navigation,
          ],
        );
      },
    );
  }
}

class _AudioStrip extends StatelessWidget {
  const _AudioStrip({super.key, required this.controller});
  final AudioController controller;

  @override
  Widget build(BuildContext context) {
    final session = MobileAudioSession.instance;
    final colors = ColorScheme.of(context);
    final l10n = context.l10n;
    final effects = VisualEffects.of(context);
    void close() => session.stop(controller);
    return Semantics(
      onDismiss: close,
      child: Dismissible(
        key: ObjectKey(controller),
        direction: DismissDirection.down,
        resizeDuration: null,
        movementDuration: effects.duration(180),
        onDismissed: (_) => close(),
        child: Obx(() {
          final item = controller.audioItem.value;
          final cover = item?.arc.cover.http2https ?? '';
          final author = item?.owner.name ?? '';
          return FutureBuilder<Color?>(
            future:
                cover.isEmpty ||
                    effects.lightweight ||
                    MediaQuery.highContrastOf(context)
                ? null
                : audioCoverSeed(cover),
            builder: (context, snapshot) {
              final accent = snapshot.data ?? colors.primary;
              return GlassSurface(
                radius: 24,
                color: Color.alphaBlend(
                  accent.withValues(alpha: .20),
                  colors.surfaceContainerHigh,
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: () => session.restore(controller),
                    child: SizedBox(
                      height: 62,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Padding(
                            padding: const EdgeInsetsDirectional.only(
                              start: 10,
                              end: 6,
                            ),
                            child: Row(
                              children: [
                                if (cover.isNotEmpty)
                                  NetworkImgLayer(
                                    src: cover,
                                    width: 42,
                                    height: 42,
                                  )
                                else
                                  const SizedBox.square(
                                    dimension: 42,
                                    child: Icon(Icons.music_note_rounded),
                                  ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: MediaQuery.withClampedTextScaling(
                                    maxScaleFactor: 1.32,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item?.arc.title ??
                                              l10n.playerNowPlaying,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                            height: 1.2,
                                          ),
                                        ),
                                        if (author.isNotEmpty)
                                          Text(
                                            author,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              height: 1.3,
                                              color: colors.onSurfaceVariant,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                                Obx(() {
                                  final playing = controller.playing.value;
                                  return IconButton(
                                    tooltip: playing
                                        ? l10n.commonPause
                                        : l10n.commonPlay,
                                    onPressed: controller.mobileReady.value
                                        ? controller.playOrPause
                                        : null,
                                    icon: controller.isBuffering.value
                                        ? const GlassMotion.wave(size: 22)
                                        : Icon(
                                            playing
                                                ? Icons.pause_rounded
                                                : Icons.play_arrow_rounded,
                                            size: 30,
                                          ),
                                  );
                                }),
                                IconButton(
                                  tooltip: l10n.audioNextTrack,
                                  onPressed: controller.playNext,
                                  icon: const Icon(
                                    Icons.skip_next_rounded,
                                    size: 27,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Positioned(
                            left: 16,
                            right: 16,
                            bottom: 0,
                            child: RepaintBoundary(
                              child: Obx(() {
                                final seconds = controller.duration.value;
                                final current = controller.position.value;
                                return LinearProgressIndicator(
                                  minHeight: 2,
                                  value: seconds <= 0
                                      ? 0
                                      : (current / seconds).clamp(0.0, 1.0),
                                  color: colors.primary,
                                  backgroundColor: colors.onSurface.withValues(
                                    alpha: .11,
                                  ),
                                );
                              }),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        }),
      ),
    );
  }
}
