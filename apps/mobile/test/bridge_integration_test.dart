// Runs the app's replay engine against the REAL native library built from
// crates/mobile_bridge (#19) on a Linux desktop host. Build it first:
//   cargo build --locked -p openroadeye-mobile
// Override the path with OPENROADEYE_BRIDGE_LIB. A missing library is a test
// failure, not a skip. This proves nothing about Android or iOS packaging.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openroadeye_mobile/src/camera/camera_gateway.dart';
import 'package:openroadeye_mobile/src/replay/replay_engine.dart';
import 'package:openroadeye_mobile/src/replay/synthetic_fixture.dart';
import 'package:openroadeye_mobile/src/session_controller.dart';

import 'fakes.dart';

void main() {
  late BridgeReplayEngine engine;

  setUpAll(() async {
    final path =
        Platform.environment['OPENROADEYE_BRIDGE_LIB'] ??
        '../../target/debug/libopenroadeye_mobile.so';
    expect(
      File(path).existsSync(),
      isTrue,
      reason:
          'native library missing: cargo build --locked -p openroadeye-mobile',
    );
    engine = BridgeReplayEngine(libraryPath: path);
    await engine.init();
  });

  test('embedded synthetic replay equals the shared fixture', () {
    final fixture = File('../../fixtures/replay/solid_crossing.jsonl')
        .readAsStringSync();
    expect(syntheticSolidCrossingJsonl, fixture);
  });

  test('init is idempotent', () async {
    await engine.init();
    await BridgeReplayEngine(libraryPath: '/nonexistent/ignored.so').init();
  });

  test('real bridge yields the golden candidate', () async {
    final candidates = await engine.replaySynthetic();
    expect(candidates, hasLength(1));
    final c = candidates.single;
    expect(c.direction, CandidateDirection.leftToRight);
    expect(c.startMs <= c.endMs, isTrue);
    expect(c.motionChecked, isFalse);
  });

  test('malformed replay input surfaces as an error, not a crash', () async {
    final bad = BridgeReplayEngine(jsonl: '{"contract_version":2}\n');
    await expectLater(bad.replaySynthetic(), throwsA(anything));
    expect(await engine.replaySynthetic(), hasLength(1)); // still usable
  });

  test(
    'unsupported camera (iOS simulator) still replays through the real bridge',
    () async {
      final controller = SessionController(
        camera: const UnsupportedCameraGateway(),
        replayEngine: engine,
      );
      await controller.initialize();
      expect(controller.phase, Phase.unsupported);
      await controller.runReplay();
      expect(controller.candidates, hasLength(1));
      expect(controller.replayFailed, isFalse);
      controller.dispose();
    },
  );

  test('controller with the real engine: replay then stop clears', () async {
    final controller = SessionController(
      camera: FakeCamera(),
      replayEngine: engine,
    );
    await controller.initialize();
    expect(controller.phase, Phase.idle);
    await controller.runReplay();
    expect(controller.candidates, hasLength(1));
    expect(controller.replayFailed, isFalse);

    await controller.start();
    expect(controller.phase, Phase.running);
    await controller.stop();
    expect(controller.candidates, isEmpty);
    controller.dispose();
  });
}
