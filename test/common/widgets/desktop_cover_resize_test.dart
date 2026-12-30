import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _OfflineCache implements ImageCacheManager {
  @override
  Stream<FileResponse> getImageFile(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
    int? maxHeight,
    int? maxWidth,
  }) => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final cache = _OfflineCache();

  Future<int?> resize(
    WidgetTester tester,
    int? height, {
    int tolerance = 16,
    String url = 'https://example.invalid/cover.jpg',
    String? key,
    int? width,
    int? diskWidth,
    int? diskHeight,
    double scale = 1,
    Map<String, String>? headers,
  }) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: CachedNetworkImage(
          imageUrl: url,
          cacheKey: key,
          cacheManager: cache,
          memCacheWidth: width,
          memCacheHeight: height,
          memCacheHeightTolerance: tolerance,
          maxWidthDiskCache: diskWidth,
          maxHeightDiskCache: diskHeight,
          httpHeaders: headers,
          scale: scale,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      ),
    );
    final provider = tester.widget<Image>(find.byType(Image).first).image;
    return provider is ResizeImage ? provider.height : null;
  }

  testWidgets(
    'compare to the active decode, not the previous request',
    (tester) async {
      expect(await resize(tester, 256), 256);
      expect(await resize(tester, 240), 256);
      expect(await resize(tester, 224), 224);
      expect(await resize(tester, 240), 240);
      expect(await resize(tester, null), isNull);
      expect(await resize(tester, 100), 100);
      expect(await resize(tester, 90), 90);
      expect(await resize(tester, 84), 90);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(await resize(tester, 82), 82);
    },
  );

  testWidgets('source, cache, headers and resize constraints reset reuse', (
    tester,
  ) async {
    expect(await resize(tester, 384, key: 'a'), 384);
    expect(await resize(tester, 368, key: 'b'), 368);
    expect(
      await resize(tester, 352, key: 'b', url: 'https://example.invalid/b.jpg'),
      352,
    );
    expect(await resize(tester, 336), 336);
    expect(await resize(tester, 320, width: 400), 320);
    expect(await resize(tester, 304), 304);
    expect(await resize(tester, 288, diskWidth: 800), 288);
    expect(await resize(tester, 272, diskWidth: 800, diskHeight: 450), 272);
    expect(await resize(tester, 256), 256);
    expect(await resize(tester, 240, scale: 2), 240);
    final headers = {'X-Test': 'a'};
    expect(await resize(tester, 224, headers: headers), 224);
    headers['X-Test'] = 'b';
    expect(await resize(tester, 208, headers: headers), 208);
    expect(await resize(tester, 192, tolerance: 0), 192);
    expect(await resize(tester, 176, tolerance: 0), 176);
  });
}
