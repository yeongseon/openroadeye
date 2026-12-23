/// Dart binding over the OpenRoadEye Rust core (contract v1).
///
/// Prototype API: [replay], and [BridgeSession] (`newSession`, `feed`, `stop`).
/// Call [initOpenRoadEyeBridge] once before use. No UI, camera or pixel data.
library;

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;

import 'src/rust/frb_generated.dart' show OpenRoadEyeBridge;

export 'src/rust/api.dart'
    show
        BridgeError,
        BridgeSession,
        CrossingDirection,
        RoadEvent,
        SessionStats,
        replay;

/// Loads the native library and initializes the bridge. Linux desktop is
/// verified using an explicit library path. Mobile callers need a packaged
/// native library for their platform.
Future<void> initOpenRoadEyeBridge({String? libraryPath}) =>
    OpenRoadEyeBridge.init(
      externalLibrary: libraryPath == null
          ? null
          : ExternalLibrary.open(libraryPath),
    );
