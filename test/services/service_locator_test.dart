import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
// Exercise the mobile method-channel backend on Linux test hosts too.
// ignore: depend_on_referenced_packages
import 'package:audio_service_platform_interface/audio_service_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:audio_service_platform_interface/method_channel_audio_service.dart';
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
    final configureRequested = Completer<void>();
    final sessionConfigured = Completer<void>();
    final mediaItemReplayed = Completer<void>();
    final playbackStateReplayed = Completer<void>();
    final messages = <MethodCall>[];
    var configureCalls = 0;
    final previousPlatform = AudioServicePlatform.instance;
    AudioServicePlatform.instance = MethodChannelAudioService();
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(clientChannel, (call) async {
      if (call.method == 'configure') {
        configureCalls++;
        if (!configureRequested.isCompleted) configureRequested.complete();
        await mediaConnection.future;
      }
      return null;
    });
    messenger.setMockMethodCallHandler(handlerChannel, (call) async {
      messages.add(call);
      if (call.method == 'setMediaItem' && !mediaItemReplayed.isCompleted) {
        mediaItemReplayed.complete();
      }
      if (call.method == 'setState' && !playbackStateReplayed.isCompleted) {
        playbackStateReplayed.complete();
      }
      return null;
    });
    messenger.setMockMethodCallHandler(sessionChannel, (call) async {
      if (call.method == 'setConfiguration' && !sessionConfigured.isCompleted) {
        sessionConfigured.complete();
      }
      return null;
    });
    addTearDown(() {
      if (!mediaConnection.isCompleted) mediaConnection.complete();
      messenger.setMockMethodCallHandler(clientChannel, null);
      messenger.setMockMethodCallHandler(handlerChannel, null);
      messenger.setMockMethodCallHandler(sessionChannel, null);
      AudioServicePlatform.instance = previousPlatform;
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
    await tester.runAsync(
      () => Future.wait([
        configureRequested.future,
        sessionConfigured.future,
      ]).timeout(const Duration(seconds: 5)),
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
    await tester.runAsync(
      () => Future.wait([
        mediaItemReplayed.future,
        playbackStateReplayed.future,
      ]).timeout(const Duration(seconds: 5)),
    );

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
