import 'dart:async';

import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:ex_piliplus/common/widgets/image/network_img_layer.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Box implements Box<dynamic> {
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => defaultValue;
  @override
  Future<void> put(dynamic key, dynamic value) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Cache implements BaseCacheManager {
  final urls = <String>[];
  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) {
    urls.add(url);
    return Stream.error(TimeoutException('test'));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _cover(String url) => NetworkImgLayer(
  src: url,
  width: 160,
  height: 90,
  type: .emote,
  desktopMotion: true,
);

void main() {
  final cache = _Cache();
  setUpAll(() {
    GStorage.setting = _Box();
    GStorage.localCache = _Box();
    CachedNetworkImageProvider.defaultCacheManager = cache;
  });
  setUp(cache.urls.clear);
  testWidgets('placeholder shares a native asset across desktop resize', (
    tester,
  ) async {
    final providers = <ImageProvider>{};
    for (var i = 0; i < 24; i++) {
      final width = 180.0 + 16 * i;
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: NetworkImgLayer(
              src: '',
              width: width,
              height: width * 9 / 16,
              type: .emote,
              desktopMotion: true,
            ),
          ),
        ),
      );
      final image = find.byType(Image);
      expect(tester.getSize(image), Size(width, width * 9 / 16));
      providers.add(tester.widget<Image>(image).image);
    }
    expect(providers, hasLength(1));
  });

  testWidgets('failed cover retries thumbnail then original, with a hard cap', (
    tester,
  ) async {
    const url = 'https://i.example.org/a.jpg';
    await tester.pumpWidget(MaterialApp(home: Center(child: _cover(url))));
    await tester.pumpAndSettle();
    expect(cache.urls, hasLength(1));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    }
    expect(cache.urls, [cache.urls.first, cache.urls.first, url]);
    expect(cache.urls.first, isNot(url));
  });
  testWidgets(
    'cached offscreen cover waits for visibility and cancels when removed',
    (tester) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: SingleChildScrollView(
            controller: scroll,
            child: Column(
              children: [
                const SizedBox(height: 900),
                _cover('https://i.example.org/b.jpg'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      expect(cache.urls, hasLength(1));
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(cache.urls, hasLength(2));
      final retry = tester
          .widgetList<CachedNetworkImage>(
            find.byType(CachedNetworkImage),
          )
          .last;
      expect(retry.disablePlaceholderOnCacheHit, isFalse);
      expect(retry.fadeInDuration, const Duration(milliseconds: 220));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 4));
      expect(cache.urls, hasLength(2));
    },
  );
}
