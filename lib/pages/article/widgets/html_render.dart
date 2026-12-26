import 'package:ex_piliplus/utils/app_scheme.dart';
import 'package:ex_piliplus/pages/article/widgets/reader_preferences.dart';
import 'package:ex_piliplus/common/assets.dart';
import 'package:ex_piliplus/common/widgets/image_viewer/hero.dart';
import 'package:ex_piliplus/models/common/image_preview_type.dart';
import 'package:ex_piliplus/utils/extension/num_ext.dart';
import 'package:ex_piliplus/utils/image_utils.dart';
import 'package:ex_piliplus/utils/page_utils.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:html/dom.dart' as dom;

Widget htmlRender({
  required BuildContext context,
  ReaderPreferences? reader,
  dom.Element? element,
  String? html,
  int? imgCount,
  List<String>? imgList,
  required double maxWidth,
}) {
  // if (kDebugMode) debugPrint('htmlRender');
  final extensions = [
    TagExtension(
      tagsToExtend: <String>{'img'},
      builder: (ExtensionContext extensionContext) {
        try {
          final Map<String, dynamic> attributes = extensionContext.attributes;
          final List<dynamic> key = attributes.keys.toList();
          String imgUrl = key.contains('src')
              ? attributes['src'] as String
              : attributes['data-src'] as String;
          imgUrl = imgUrl.contains('@') ? imgUrl.split('@').first : imgUrl;
          final bool isEmote = imgUrl.contains('/emote/');
          final bool isMall = imgUrl.contains('/mall/');
          if (isMall) {
            return const SizedBox.shrink();
          }

          String? clazz = attributes['class'];
          String? height = RegExp(
            r'max-height:(\d+)px',
          ).firstMatch('${attributes['style']}')?.group(1);
          if (clazz?.contains('cut-off') == true || height != null) {
            return CachedNetworkImage(
              width: maxWidth,
              gaplessPlayback: true,
              memCacheWidth: maxWidth.cacheSize(context),
              height: height != null ? double.parse(height) : null,
              imageUrl: ImageUtils.thumbnailUrl(imgUrl),
              fit: BoxFit.contain,
              placeholder: (_, _) => const SizedBox.shrink(),
            );
          }
          final width = isEmote ? 22.0 : maxWidth;
          return GestureDetector(
            onTap: () => PageUtils.imageView(
              imgList: [SourceModel(url: imgUrl)],
              quality: 60,
            ),
            child: fromHero(
              tag: imgUrl,
              child: CachedNetworkImage(
                width: width,
                gaplessPlayback: true,
                height: isEmote ? 22.0 : null,
                memCacheWidth: width.cacheSize(context),
                imageUrl: ImageUtils.thumbnailUrl(imgUrl, 60),
                fadeInDuration: const Duration(milliseconds: 120),
                fadeOutDuration: const Duration(milliseconds: 120),
                placeholder: (context, url) => Image.asset(Assets.loading),
              ),
            ),
          );
        } catch (err) {
          if (kDebugMode) debugPrint('错误的HTML: $element');
          return const SizedBox.shrink();
        }
      },
    ),
  ];
  void openLink(String? raw, Map<String, String> _, dom.Element? _) {
    if (raw == null || raw.trim().isEmpty) return;
    final url = Uri.tryParse(raw.startsWith('//') ? 'https:$raw' : raw);
    if (url != null &&
        const {'http', 'https', 'bilibili'}.contains(url.scheme)) {
      PiliScheme.routePushFromUrl(url.toString());
    }
  }

  final style = {
    'html': Style(
      fontSize: FontSize(reader?.size ?? 16),
      color: reader == null ? null : ColorScheme.of(context).onSurface,
      fontFamily: reader?.family,
      fontFamilyFallback: reader?.fallback,
      textAlign: reader?.justify == true ? TextAlign.justify : null,
      lineHeight: LineHeight.percent((reader?.line ?? 1.6) * 100),
      letterSpacing: 0.3,
    ),
    'body': Style(margin: Margins.zero, padding: HtmlPaddings.zero),
    'a': Style(
      color: Theme.of(context).colorScheme.primary,
      textDecoration: TextDecoration.none,
    ),
    'br': Style(
      lineHeight: LineHeight.percent(-1),
    ),
    'p': Style(
      textAlign: reader?.justify == true ? TextAlign.justify : null,
      margin: Margins.only(bottom: reader == null ? 4 : 0),
    ),
    'span': Style(
      fontSize: reader == null ? FontSize.large : null,
      height: Height(1.8),
    ),
    'div': Style(height: Height.auto()),
    'li > p': Style(
      display: Display.inline,
    ),
    'li': Style(
      padding: HtmlPaddings.only(bottom: 4),
      textAlign: TextAlign.justify,
    ),
    'img': Style(margin: Margins.only(top: 4, bottom: 4)),
    'h1,h2': Style(
      fontSize: FontSize.xLarge,
      fontWeight: FontWeight.bold,
      margin: Margins.only(bottom: 8),
    ),
    'h3,h4,h5': Style(
      fontSize: FontSize(16),
      fontWeight: FontWeight.bold,
      margin: Margins.only(bottom: 4),
    ),
    'figcaption': Style(
      fontSize: FontSize.large,
      textAlign: TextAlign.center,
    ),
    'strong': Style(fontWeight: FontWeight.bold),
    'figure': Style(
      margin: Margins.zero,
    ),
  };
  return element != null
      ? Html.fromElement(
          documentElement: element,
          extensions: extensions,
          onLinkTap: reader == null ? null : openLink,
          style: style,
        )
      : Html(
          data: html,
          extensions: extensions,
          onLinkTap: reader == null ? null : openLink,
          style: style,
        );
}
