import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'channel_camera_gateway.dart';

/// iOS implementation backed by the AVFoundation driver in `ios/Runner`. The
/// preview is a native `AVCaptureVideoPreviewLayer` platform view; Dart never
/// sees frames.
class IosCameraGateway extends ChannelCameraGateway {
  IosCameraGateway({super.channel});

  static const String channelName = ChannelCameraGateway.channelName;
  static const String previewViewType = ChannelCameraGateway.previewViewType;

  /// Asks the native side whether a rear camera exists. The iOS simulator has
  /// none, so it reports unsupported (the synthetic replay stays available).
  /// Any failure, or a missing native handler, also means unsupported.
  @override
  Future<bool> isSupported() async {
    try {
      return await channel.invokeMethod<Object?>('isSupported') == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Widget buildPreview(BuildContext context) =>
      const UiKitView(viewType: previewViewType);
}
