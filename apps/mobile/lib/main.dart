import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'src/app.dart';
import 'src/camera/platform_camera_gateway.dart';
import 'src/replay/replay_engine.dart';
import 'src/session_controller.dart';

/// Optional explicit native library path, e.g.
/// `--dart-define=OPENROADEYE_BRIDGE_LIB=/path/libopenroadeye_mobile.so`.
/// Empty means the platform default loader (Android: jniLibs; iOS: the
/// statically linked process symbols).
const String _bridgeLibrary = String.fromEnvironment('OPENROADEYE_BRIDGE_LIB');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    OpenRoadEyeApp(
      controller: SessionController(
        camera: createPlatformCameraGateway(),
        replayEngine: BridgeReplayEngine(
          libraryPath: _bridgeLibrary.isEmpty ? null : _bridgeLibrary,
          // iOS links the Rust static library into the executable.
          processSymbols:
              !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS,
        ),
      ),
    ),
  );
}
