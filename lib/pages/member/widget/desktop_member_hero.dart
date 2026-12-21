import 'dart:io' show Platform;

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:ex_piliplus/common/widgets/desktop_hero_background.dart';
import 'package:ex_piliplus/common/widgets/desktop_motion.dart';
import 'package:ex_piliplus/common/widgets/pendant_avatar.dart';
import 'package:ex_piliplus/models/common/image_preview_type.dart';
import 'package:ex_piliplus/models_new/space/space/data.dart';
import 'package:ex_piliplus/pages/fan/view.dart';
import 'package:ex_piliplus/pages/follow/view.dart';
import 'package:ex_piliplus/pages/member/controller.dart';
import 'package:ex_piliplus/utils/bili_utils.dart';
import 'package:ex_piliplus/utils/extension/l10n_ext.dart';
import 'package:ex_piliplus/utils/extension/string_ext.dart';
import 'package:ex_piliplus/models_new/space/space/images.dart';
import 'package:ex_piliplus/utils/num_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:ex_piliplus/utils/utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

// Space decoration previews can be mobile-sized. Keep the original source
// and its query string intact, including on high-density desktop displays.
List<String> desktopMemberCoverSources(
  SpaceImages? images,
  Brightness brightness, {
  String? topPhoto,
}) {
  final covers = images?.collectionTopSimple?.top?.imgUrls;
  final web = topPhoto?.trim().http2https;
  final uri = Uri.tryParse(web ?? '');
  final rendition =
      web != null &&
          uri != null &&
          uri.host.endsWith('.hdslb.com') &&
          !uri.hasQuery &&
          !uri.path.contains('@')
      ? '$web@3840w_400h_1c_100q.webp'
      : null;
  return <String>{
    for (final source in [
      rendition,
      web,
      if (covers != null)
        for (final cover in covers) ...[cover.fullCover, cover.header],

      if (brightness == Brightness.dark) images?.nightImgurl,
      images?.imgUrl,
      images?.nightImgurl,
    ])
      if (source != null && source.trim().isNotEmpty) source.trim().http2https,
  }.toList(growable: false);
}

class DesktopMemberHero extends StatelessWidget {
  const DesktopMemberHero({
    super.key,
    required this.controller,
    required this.data,
    required this.actions,
    required this.onMedal,
  });
  final MemberController controller;
  final SpaceData data;
  final List<Widget> actions;
  final VoidCallback onMedal;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      key: ValueKey(controller.mid),
      future: controller.desktopTopPhoto,
      builder: (context, snapshot) => _header(context, snapshot.data),
    );
  }

  Widget _header(BuildContext context, String? topPhoto) {
    final scheme = ColorScheme.of(context);
    final reduced = DesktopMotion.reduced(context);
    final images = data.images;
    final collection = images?.collectionTopSimple?.top?.imgUrls;
    final cover = collection?.firstOrNull;
    final sources = desktopMemberCoverSources(
      images,
      scheme.brightness,
      topPhoto: topPhoto,
    );
    final url = sources.firstOrNull ?? '';
    Widget bannerImage(int index) => CachedNetworkImage(
      key: ValueKey(sources[index]),
      imageUrl: sources[index],
      filterQuality: FilterQuality.medium,
      fit: BoxFit.cover,
      alignment:
          topPhoto?.isNotEmpty == true &&
              sources[index].startsWith(topPhoto.http2https)
          ? Alignment.center
          : Alignment(0, cover?.dy.clamp(-1.0, 1.0) ?? 0),
      errorBuilder: (_, _, _) => index + 1 < sources.length
          ? bannerImage(index + 1)
          : const SizedBox.shrink(),
      fadeInDuration: reduced
          ? Duration.zero
          : const Duration(milliseconds: 180),
    );
    final foreground = LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final banner = DesktopHeroBackground.heightFor(width);
        final margin = ((width - 1440) / 2).clamp(
          width < 600 ? 16.0 : 32.0,
          double.infinity,
        );
        final overlap = width < 720 ? 24.0 : 36.0;
        return Stack(
          children: [
            SizedBox(
              height: banner,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: url.isEmpty
                        ? null
                        : () => PageUtils.imageView(
                            imgList: topPhoto?.isNotEmpty == true
                                ? [SourceModel(url: topPhoto.http2https)]
                                : collection?.isNotEmpty == true
                                ? [
                                    for (final img in collection!)
                                      SourceModel(
                                        url: img.fullCover.http2https,
                                      ),
                                  ]
                                : [SourceModel(url: url)],
                          ),
                  ),
                  Positioned(
                    top: 12 + MediaQuery.viewPaddingOf(context).top,
                    left: Platform.isMacOS && width > 360 ? 86 : 12,
                    right: 12,
                    child: Row(
                      children: [
                        _toolbar([const BackButton()]),
                        const Spacer(),
                        _toolbar(actions),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (data.card != null)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  margin,
                  banner - overlap,
                  margin,
                  14,
                ),
                child: _identity(context, width, overlap),
              ),
          ],
        );
      },
    );
    return DesktopHeroBackground(
      image: sources.isEmpty ? null : bannerImage(0),
      foreground: foreground,
    );
  }

  Widget _toolbar(List<Widget> children) => Material(
    color: const Color(0x80000000),
    borderRadius: BorderRadius.circular(28),
    child: IconTheme(
      data: const IconThemeData(color: Colors.white, size: 21),
      child: Row(mainAxisSize: MainAxisSize.min, children: children),
    ),
  );

  Widget _identity(BuildContext context, double width, double overlap) {
    final card = data.card!;
    final scheme = ColorScheme.of(context);
    final l = context.l10n;
    final small = width < 720;
    final size = small ? 68.0 : 98.0;
    final avatar = SizedBox(
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: scheme.surface,
          boxShadow: const [
            BoxShadow(
              color: Color(0x26000000),
              blurRadius: 20,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: PendantAvatar(
          card.face,
          size: size,
          badgeSize: 21,
          pendantImage: card.pendant?.image,
          pendentOffset: 14,
          officialType: card.officialVerify?.type,
          vipStatus: card.vip?.status,
          roomId: data.live?.liveStatus == 1 ? data.live?.roomid : null,
          onTap: card.face.http2https.isEmpty
              ? null
              : () => PageUtils.imageView(
                  imgList: [SourceModel(url: card.face.http2https)],
                ),
        ),
      ),
    );
    Widget stat(int? count, String label, [VoidCallback? tap]) => InkWell(
      onTap: tap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text.rich(
          TextSpan(
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            children: [
              TextSpan(
                text: NumUtils.numFormat(count),
                style: TextStyle(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
              TextSpan(text: ' $label'),
            ],
          ),
        ),
      ),
    );
    final sign = card.sign?.trim();
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: InkWell(
                onTap: () => Utils.copyText(card.name ?? ''),
                child: Text(
                  card.name ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: small ? 19 : 24,
                    fontWeight: FontWeight.w700,
                    color: card.vip?.status == 1
                        ? scheme.primary
                        : scheme.onSurface,
                  ),
                ),
              ),
            ),
            if (card.levelInfo?.currentLevel case final level?) ...[
              const SizedBox(width: 10),
              BiliUtils.levelPicture(
                level,
                isSeniorMember: card.levelInfo?.identity == 2,
                height: 13,
              ),
            ],
            if (!small && card.vip?.status == 1)
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    child: Text(
                      card.vip?.label?.text ?? l.accountPremium,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 3),
        Wrap(
          spacing: 16,
          children: [
            stat(
              card.fans,
              l.mineFollowers,
              () => FansPage.toFansPage(mid: card.mid, name: card.name),
            ),
            stat(
              card.attention,
              l.mineFollowing,
              () => FollowPage.toFollowPage(mid: card.mid, name: card.name),
            ),
            stat(card.likes?.likeNum, l.memberLikesReceived),
          ],
        ),
        if (sign != null && sign.isNotEmpty)
          Tooltip(
            message: sign,
            child: Text(
              sign,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
          ),
      ],
    );
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            avatar,
            SizedBox(width: small ? 12 : 24),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: overlap),
                child: info,
              ),
            ),
            if (!small) ...[
              const SizedBox(width: 16),
              Padding(
                padding: EdgeInsets.only(top: overlap),
                child: _buttons(context),
              ),
            ],
          ],
        ),
        if (small) _buttons(context),
      ],
    );
  }

  Widget _buttons(BuildContext context) {
    final l = context.l10n;
    final owner = controller.account.mid == controller.mid;
    return Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (controller.medal == 1 || data.card?.liveFansWearing != null)
          IconButton(
            tooltip: l.memberFanMedalWall,
            onPressed: onMedal,
            icon: const Icon(Icons.workspace_premium_outlined),
          ),
        if (!owner)
          IconButton.outlined(
            tooltip: l.settingsUnreadPrivateMessages,
            onPressed: controller.account.isLogin
                ? () => Get.toNamed(
                    '/whisperDetail',
                    arguments: {
                      'talkerId': controller.mid,
                      'mid': controller.mid,
                      'face': data.card?.face,
                      'name': data.card?.name,
                      'isLive': data.live?.liveStatus == 1,
                    },
                  )
                : null,
            icon: const Icon(Icons.mail_outline, size: 20),
          ),
        Obx(() {
          final relation = controller.relation.value;
          final label = owner
              ? l.memberEditProfile
              : switch (relation) {
                  1 => l.memberQuietlyFollowing,
                  2 => l.memberFollowing,
                  4 || 6 => l.memberMutualFollow,
                  128 => l.memberRemoveFromBlocked,
                  -10 => l.memberSpecialFollow,
                  _ => l.memberFollow,
                };
          return FilledButton.icon(
            onPressed: !owner && relation == -1
                ? null
                : () => controller.onFollow(context),
            style: relation != 0 || owner
                ? FilledButton.styleFrom(
                    backgroundColor: ColorScheme.of(context).secondaryContainer,
                    foregroundColor: ColorScheme.of(context)
                        .onSecondaryContainer,
                  )
                : null,
            icon: Icon(
              owner
                  ? Icons.edit_outlined
                  : relation == 0
                  ? Icons.add
                  : relation == 128
                  ? Icons.block
                  : Icons.check,
              size: 17,
            ),
            label: Text(label),
          );
        }),
      ],
    );
  }
}
