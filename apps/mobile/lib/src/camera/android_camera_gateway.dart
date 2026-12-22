import 'package:flutter/widgets.dart';

import 'channel_camera_gateway.dart';

/// Android implementation backed by the native CameraX session in
/// `android/app/src/main/kotlin`. The preview is a native `PreviewView`
/// platform view; Dart never sees frames.
class AndroidCameraGateway extends ChannelCameraGateway {
  AndroidCameraGateway({super.channel});

  static const String channelName = ChannelCameraGateway.channelName;
  static const String previewViewType = ChannelCameraGateway.previewViewType;

  @override
  Future<bool> isSupported() async => true;

  @override
  Widget buildPreview(BuildContext context) =>
      const AndroidView(viewType: previewViewType);
}
