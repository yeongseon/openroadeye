import 'package:flutter/services.dart';

import 'camera_gateway.dart';

/// Shared MethodChannel protocol (`openroadeye/camera`) spoken by the native
/// camera on every platform: `requestPermission` ("granted"/"denied"),
/// `start`, `stop`, `diagnostics`, and optionally `isSupported` (bool).
/// Platform subclasses supply only [isSupported] and [buildPreview].
abstract class ChannelCameraGateway implements CameraGateway {
  ChannelCameraGateway({MethodChannel? channel})
    : channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'openroadeye/camera';
  static const String previewViewType = 'openroadeye/camera_preview';

  final MethodChannel channel;

  @override
  Future<bool> requestPermission() async {
    try {
      return await channel.invokeMethod<String>('requestPermission') ==
          'granted';
    } on PlatformException catch (e) {
      throw CameraGatewayException(e.code);
    }
  }

  @override
  Future<void> start() => _invoke('start');

  @override
  Future<void> stop() => _invoke('stop');

  @override
  Future<CameraDiagnostics> pollDiagnostics() async {
    try {
      return CameraDiagnostics.fromMap(
        await channel.invokeMapMethod<Object?, Object?>('diagnostics'),
      );
    } on PlatformException catch (e) {
      throw CameraGatewayException(e.code);
    }
  }

  Future<void> _invoke(String method) async {
    try {
      await channel.invokeMethod<void>(method);
    } on PlatformException catch (e) {
      throw CameraGatewayException(e.code);
    }
  }
}
