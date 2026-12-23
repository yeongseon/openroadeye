import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'camera_gateway.dart';

/// Android implementation backed by the native CameraX session in
/// `android/app/src/main/kotlin`. The preview is a native `PreviewView`
/// platform view; Dart never sees frames.
class AndroidCameraGateway implements CameraGateway {
  AndroidCameraGateway({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'openroadeye/camera';
  static const String previewViewType = 'openroadeye/camera_preview';

  final MethodChannel _channel;

  @override
  Future<bool> isSupported() async => true;

  @override
  Future<bool> requestPermission() async {
    try {
      return await _channel.invokeMethod<String>('requestPermission') ==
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
        await _channel.invokeMapMethod<Object?, Object?>('diagnostics'),
      );
    } on PlatformException catch (e) {
      throw CameraGatewayException(e.code);
    }
  }

  Future<void> _invoke(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } on PlatformException catch (e) {
      throw CameraGatewayException(e.code);
    }
  }

  @override
  Widget buildPreview(BuildContext context) =>
      const AndroidView(viewType: previewViewType);
}

/// Picks the gateway for the running platform.
CameraGateway createPlatformCameraGateway() {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return AndroidCameraGateway();
  }
  return const UnsupportedCameraGateway();
}
