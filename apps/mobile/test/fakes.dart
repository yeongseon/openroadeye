import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:openroadeye_mobile/src/camera/camera_gateway.dart';
import 'package:openroadeye_mobile/src/replay/replay_engine.dart';

/// Camera gateway whose every step is controlled by the test.
class FakeCamera implements CameraGateway {
  bool supported = true;
  bool permission = true;
  Completer<void>? startGate;
  Completer<bool>? permissionGate;
  Object? startError;
  Object? pollError;
  CameraDiagnostics diagnostics = const CameraDiagnostics(
    analyzedFrames: 7,
    width: 640,
    height: 480,
    previewStreaming: true,
  );
  Completer<CameraDiagnostics>? pollGate;

  int startCalls = 0;
  int stopCalls = 0;
  int pollCalls = 0;

  /// Mirrors the native contract: true only between a completed start and stop.
  bool bound = false;
  int _nativeGeneration = 0;

  @override
  Future<bool> isSupported() async => supported;

  @override
  Future<bool> requestPermission() {
    final gate = permissionGate;
    return gate != null ? gate.future : Future.value(permission);
  }

  @override
  Future<void> start() async {
    startCalls++;
    final generation = ++_nativeGeneration;
    final gate = startGate;
    if (gate != null) await gate.future;
    if (generation != _nativeGeneration) {
      // Same rule as the native side: a cancelled start never binds.
      throw const CameraGatewayException('cancelled');
    }
    final error = startError;
    if (error != null) throw error;
    bound = true;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    _nativeGeneration++;
    bound = false;
  }

  @override
  Future<CameraDiagnostics> pollDiagnostics() async {
    pollCalls++;
    final error = pollError;
    if (error != null) throw error;
    final gate = pollGate;
    return gate != null ? gate.future : diagnostics;
  }

  @override
  Widget buildPreview(BuildContext context) =>
      const SizedBox.expand(key: Key('fake-preview'));
}

class FakeReplay implements ReplayEngine {
  Object? initError;
  Object? replayError;
  Completer<List<Candidate>>? gate;
  int replayCalls = 0;
  List<Candidate> result = const [
    Candidate(
      id: 1,
      direction: CandidateDirection.leftToRight,
      startMs: 300,
      endMs: 600,
      motionChecked: false,
    ),
  ];

  @override
  Future<void> init() async {
    final error = initError;
    if (error != null) throw error;
  }

  @override
  Future<List<Candidate>> replaySynthetic() async {
    replayCalls++;
    final error = replayError;
    if (error != null) throw error;
    final g = gate;
    return g != null ? g.future : result;
  }
}
