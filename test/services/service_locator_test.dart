import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:ex_piliplus/services/service_locator.dart';
import 'package:ex_piliplus/utils/storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

class _MemoryBox implements Box<dynamic> {
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => defaultValue;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory cacheDirectory;
  late DefaultCacheManager cache;
  setUpAll(() async {
    cacheDirectory = await Directory.systemTemp.createTemp(
      'audio-startup-test-',
    );
    cache = await DefaultCacheManager.init(
      cacheDirectoryProvider: () async => cacheDirectory,
    );
  });
  tearDownAll(() async {
    await cache.dispose();
    await cacheDirectory.delete(recursive: true);
  });

  testWidgets('UI and playback state survive a late media service connection', (
    tester,
  ) async {
    GStorage.setting = _MemoryBox();
    const clientChannel = MethodChannel(
      'com.ryanheise.audio_service.client.methods',
    );
    const handlerChannel = MethodChannel(
      'com.ryanheise.audio_service.handler.methods',
    );
    const sessionChannel = MethodChannel('com.ryanheise.audio_session');
    final mediaConnection = Completer<void>();
    final messages = <MethodCall>[];
    var configureCalls = 0;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(clientChannel, (call) async {
      if (call.method == 'configure') {
        configureCalls++;
        await mediaConnection.future;
      }
      return null;
    });
    messenger.setMockMethodCallHandler(handlerChannel, (call) async {
      messages.add(call);
      return null;
    });
    messenger.setMockMethodCallHandler(sessionChannel, (_) async => null);
    addTearDown(() {
      messenger.setMockMethodCallHandler(clientChannel, null);
      messenger.setMockMethodCallHandler(handlerChannel, null);
      messenger.setMockMethodCallHandler(sessionChannel, null);
    });

    setupServiceLocator();
    final handler = videoPlayerServiceHandler!;
    var playCalls = 0;
    handler.onPlay = () async {
      playCalls++;
    };
    handler.isPlaying = () => true;
    handler.setMediaItem(
      const MediaItem(id: 'test-video', title: 'Current video'),
    );
    handler.playbackState.add(
      PlaybackState(
        playing: true,
        processingState: AudioProcessingState.ready,
      ),
    );

    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Text('App is usable'),
      ),
    );
    await tester.pump();

    expect(find.text('App is usable'), findsOneWidget);
    expect(mediaConnection.isCompleted, isFalse);
    expect(audioSessionHandler, isNotNull);
    expect(configureCalls, 1);
    setupServiceLocator();
    expect(videoPlayerServiceHandler, same(handler));

    mediaConnection.complete();
    await tester.pump();
    await tester.pump();

    expect(configureCalls, 1);
    expect(
      messages.where((call) => call.method == 'setMediaItem'),
      contains(
        isA<MethodCall>().having(
          (call) => (call.arguments as Map)['mediaItem']['id'],
          'current media item',
          'test-video',
        ),
      ),
    );
    expect(
      messages.where((call) => call.method == 'setState'),
      contains(
        isA<MethodCall>().having(
          (call) => (call.arguments as Map)['state']['playing'],
          'current playback state',
          true,
        ),
      ),
    );
    await handler.play();
    expect(playCalls, 1);
    expect(tester.takeException(), isNull);
  });
}
