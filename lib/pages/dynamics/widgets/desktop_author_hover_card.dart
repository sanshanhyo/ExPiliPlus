import 'package:ex_piliplus/common/widgets/glass_motion.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:dio/dio.dart' show CancelToken;
import 'package:ex_piliplus/common/widgets/desktop_motion_surface.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/http/loading_state.dart';
import 'package:ex_piliplus/http/member.dart';
import 'package:ex_piliplus/models_new/space/space/data.dart';
import 'package:ex_piliplus/utils/accounts.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:material_ui/material_ui.dart';

class DesktopAuthorHoverCard extends StatefulWidget {
  const DesktopAuthorHoverCard({
    super.key,
    required this.mid,
    required this.name,
    required this.face,
    required this.child,
    this.loadSpace,
  });

  final int mid;
  final String name;
  final String? face;
  final Widget child;
  final Future<LoadingState<SpaceData>> Function(int mid, CancelToken token)?
  loadSpace;

  @override
  State<DesktopAuthorHoverCard> createState() => _DesktopAuthorHoverCardState();
}

typedef _CardInfo = ({
  String? sign,
  int? fans,
  List<String> titles,
});

class _DesktopAuthorHoverCardState extends State<DesktopAuthorHoverCard> {
  static const _delay = Duration(milliseconds: 550);
  static const _ttl = Duration(minutes: 5);
  static final _cache = <(int, int), ({DateTime expires, _CardInfo info})>{};

  final _portal = OverlayPortalController();
  Timer? _timer;
  CancelToken? _token;
  late Future<_CardInfo?> _info;

  void _arm() {
    _timer?.cancel();
    _timer = Timer(_delay, () {
      if (!mounted) return;
      _info = _load();
      _portal.show();
    });
  }

  void _dismiss() {
    _timer?.cancel();
    _token?.cancel();
    _token = null;
    if (_portal.isShowing) _portal.hide();
  }

  Future<_CardInfo?> _load() async {
    final mid = widget.mid;
    final key = (Accounts.main.mid, mid);
    final now = DateTime.now();
    final cached = _cache.remove(key);
    if (cached != null && cached.expires.isAfter(now)) {
      _cache[key] = cached;
      return cached.info;
    }
    final token = CancelToken();
    _token = token;
    try {
      final result =
          await (widget.loadSpace?.call(mid, token) ??
              MemberHttp.space(mid: mid, cancelToken: token));
      if (token.isCancelled || result is! Success<SpaceData>) return null;
      final data = result.response;
      final info = (
        sign: data.card?.sign?.trim(),
        fans: data.card?.fans,
        titles: (data.archive?.item ?? [])
            .map((item) => item.title)
            .whereType<String>()
            .where((title) => title.isNotEmpty)
            .take(2)
            .toList(),
      );
      _cache[key] = (expires: DateTime.now().add(_ttl), info: info);
      if (_cache.length > 48) _cache.remove(_cache.keys.first);
      return info;
    } catch (_) {
      return null;
    } finally {
      if (identical(_token, token)) _token = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _token?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _portal,
      overlayChildBuilder: (context, layout) {
        final anchor = MatrixUtils.transformRect(
          layout.childPaintTransform,
          Offset.zero & layout.childSize,
        );
        return IgnorePointer(
          child: CustomSingleChildLayout(
            delegate: _CardLayout(anchor),
            child: DesktopMotionEntrance(
              alignment: Alignment.topLeft,
              child: _buildCard(context),
            ),
          ),
        );
      },
      child: MouseRegion(
        onEnter: (_) => _arm(),
        onExit: (_) => _dismiss(),
        child: Listener(
          onPointerDown: (_) => _dismiss(),
          child: widget.child,
        ),
      ),
    );
  }

  Widget _buildCard(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surfaceContainerHigh,
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: FutureBuilder<_CardInfo?>(
          future: _info,
          builder: (context, snapshot) {
            final info = snapshot.data;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  spacing: 9,
                  children: [
                    NetworkImgLayer(
                      src: widget.face,
                      width: 32,
                      height: 32,
                      type: .avatar,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall,
                          ),
                          if (info?.fans case final int fans)
                            Text(
                              context.l10n.memberFollowerCount(
                                NumUtils.numFormat(fans),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (snapshot.connectionState == ConnectionState.waiting)
                      const SizedBox.square(
                        dimension: 13,
                        child: GlassMotion.ring(),
                      ),
                  ],
                ),
                if (info?.sign case final String sign when sign.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      sign,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (info != null && info.titles.isNotEmpty) ...[
                  const Divider(height: 14),
                  for (final title in info.titles)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        spacing: 6,
                        children: [
                          const Icon(Icons.play_circle_outline, size: 14),
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CardLayout extends SingleChildLayoutDelegate {
  const _CardLayout(this.anchor);

  final Rect anchor;
  static const _margin = 8.0;

  @override
  BoxConstraints getConstraintsForChild(
    BoxConstraints constraints,
  ) => BoxConstraints(
    maxHeight: math.max(0, constraints.maxHeight - 2 * _margin),
    minWidth: math.min(248, math.max(0, constraints.maxWidth - 2 * _margin)),
    maxWidth: math.min(248, math.max(0, constraints.maxWidth - 2 * _margin)),
  );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final maxX = math.max(_margin, size.width - childSize.width - _margin);
    final maxY = math.max(_margin, size.height - childSize.height - _margin);
    final right = anchor.right + _margin;
    final left = anchor.left - childSize.width - _margin;
    final x = right <= maxX ? right : left;
    return Offset(
      x.clamp(_margin, maxX),
      anchor.top.clamp(_margin, maxY),
    );
  }

  @override
  bool shouldRelayout(_CardLayout oldDelegate) => anchor != oldDelegate.anchor;
}
