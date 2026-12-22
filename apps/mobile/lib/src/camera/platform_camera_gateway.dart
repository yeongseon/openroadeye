import 'package:flutter/foundation.dart';

import 'android_camera_gateway.dart';
import 'camera_gateway.dart';
import 'ios_camera_gateway.dart';

/// Picks the gateway for the running platform.
CameraGateway createPlatformCameraGateway() {
  if (kIsWeb) return const UnsupportedCameraGateway();
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => AndroidCameraGateway(),
    TargetPlatform.iOS => IosCameraGateway(),
    _ => const UnsupportedCameraGateway(),
  };
}
