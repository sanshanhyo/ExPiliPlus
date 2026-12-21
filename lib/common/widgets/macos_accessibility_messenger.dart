import 'dart:ui' as ui;

import 'package:flutter/services.dart';

/// The macOS embedder forwards accessibility notifications without calling
/// FlutterReply. Asking for a reply leaves SemanticsNode.sendEvent's error
/// listener (and its render tree) rooted by the engine after route disposal.
final class MacOSAccessibilityMessenger extends BinaryMessenger {
  const MacOSAccessibilityMessenger(this.delegate, this.sendPlatformMessage);

  final BinaryMessenger delegate;
  final void Function(String, ByteData?, ui.PlatformMessageResponseCallback?)
  sendPlatformMessage;

  @override
  Future<ByteData?>? send(String channel, ByteData? message) {
    if (channel == SystemChannels.accessibility.name &&
        message != null &&
        _isNotification(message)) {
      sendPlatformMessage(channel, message, null);
      return Future<ByteData?>.value();
    }
    return delegate.send(channel, message);
  }

  static bool _isNotification(ByteData message) {
    try {
      final event = SystemChannels.accessibility.codec.decodeMessage(message);
      return event is Map &&
          event['data'] is Map &&
          const {
            'tap',
            'longPress',
            'focus',
            'tooltip',
            'announce',
          }.contains(event['type']);
    } catch (_) {
      // Preserve the normal channel contract for unfamiliar encodings.
      return false;
    }
  }

  @override
  void setMessageHandler(String channel, MessageHandler? handler) =>
      delegate.setMessageHandler(channel, handler);

  @override
  @Deprecated("Use ServicesBinding.instance.channelBuffers.push instead.")
  Future<void> handlePlatformMessage(
    String channel,
    ByteData? data,
    ui.PlatformMessageResponseCallback? callback,
  ) => delegate.handlePlatformMessage(channel, data, callback);
}
