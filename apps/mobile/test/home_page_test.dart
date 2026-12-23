import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openroadeye_mobile/src/app.dart';
import 'package:openroadeye_mobile/src/camera/camera_gateway.dart';
import 'package:openroadeye_mobile/src/replay/replay_engine.dart';
import 'package:openroadeye_mobile/src/session_controller.dart';

import 'fakes.dart';

const _poll = Duration(seconds: 1);

Future<(SessionController, FakeCamera, FakeReplay)> pumpApp(
  WidgetTester tester, {
  FakeCamera? camera,
  FakeReplay? replay,
}) async {
  final cam = camera ?? FakeCamera();
  final rep = replay ?? FakeReplay();
  final controller = SessionController(
    camera: cam,
    replayEngine: rep,
    pollInterval: _poll,
  );
  await tester.pumpWidget(OpenRoadEyeApp(controller: controller));
  await tester.pump();
  return (controller, cam, rep);
}

Future<void> unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(_poll * 2);
}

Finder get startStop => find.byKey(const Key('start-stop'));
Finder get replayButton => find.byKey(const Key('replay'));
Finder get preview => find.byKey(const Key('fake-preview'));
String status(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('status'))).data!;

void main() {
  group('initial states', () {
    testWidgets('shows initializing, then ready', (tester) async {
      final gate = Completer<void>();
      final cam = FakeCamera();
      final controller = SessionController(
        camera: cam,
        replayEngine: _SlowInit(gate.future),
        pollInterval: _poll,
      );
      await tester.pumpWidget(OpenRoadEyeApp(controller: controller));
      expect(find.byKey(const Key('initializing')), findsOneWidget);
      expect(status(tester), 'Initializing');
      expect(tester.widget<FilledButton>(startStop).onPressed, isNull);
      expect(tester.widget<OutlinedButton>(replayButton).onPressed, isNull);

      gate.complete();
      await tester.pump();
      await tester.pump();
      expect(status(tester), 'Ready');
      expect(find.text('Start'), findsOneWidget);
      expect(tester.widget<FilledButton>(startStop).onPressed, isNotNull);
      await unmount(tester);
    });

    testWidgets('unsupported platform disables Start', (tester) async {
      await pumpApp(tester, camera: FakeCamera()..supported = false);
      expect(status(tester), 'Camera unsupported on this platform');
      expect(tester.widget<FilledButton>(startStop).onPressed, isNull);
      await unmount(tester);
    });

    testWidgets('unavailable bridge shows an error, camera stays usable', (
      tester,
    ) async {
      await pumpApp(tester, replay: FakeReplay()..initError = StateError('x'));
      expect(find.byKey(const Key('replay-error')), findsOneWidget);
      expect(tester.widget<OutlinedButton>(replayButton).onPressed, isNull);
      expect(tester.widget<FilledButton>(startStop).onPressed, isNotNull);
      await unmount(tester);
    });
  });

  group('lifecycle', () {
    testWidgets('start, poll diagnostics, stop', (tester) async {
      final (_, cam, _) = await pumpApp(tester);
      await tester.tap(startStop);
      await tester.pump();
      await tester.pump();
      expect(status(tester), 'Running');
      expect(preview, findsOneWidget);
      expect(find.text('Stop'), findsOneWidget);
      expect(cam.bound, isTrue);

      await tester.pump(_poll);
      await tester.pump();
      expect(find.text('Frames 7 · 640×480'), findsOneWidget);

      await tester.tap(startStop);
      await tester.pump();
      await tester.pump();
      expect(status(tester), 'Ready');
      expect(preview, findsNothing);
      expect(find.byKey(const Key('diagnostics')), findsNothing);
      expect(cam.bound, isFalse);
      expect(cam.stopCalls, 1);

      // The poll timer is gone after Stop.
      final polls = cam.pollCalls;
      await tester.pump(_poll * 3);
      expect(cam.pollCalls, polls);
      await unmount(tester);
    });

    testWidgets('permission denied is shown and can be retried', (
      tester,
    ) async {
      final cam = FakeCamera()..permission = false;
      await pumpApp(tester, camera: cam);
      await tester.tap(startStop);
      await tester.pump();
      await tester.pump();
      expect(status(tester), 'Camera permission denied');
      expect(cam.startCalls, 0);
      expect(preview, findsNothing);
      expect(find.text('Start'), findsOneWidget);

      cam.permission = true;
      await tester.tap(startStop);
      await tester.pump();
      await tester.pump();
      expect(status(tester), 'Running');
      await unmount(tester);
    });

    testWidgets('native permission_denied on start is shown as denied', (
      tester,
    ) async {
      final cam = FakeCamera()
        ..startError = const CameraGatewayException('permission_denied');
      await pumpApp(tester, camera: cam);
      await tester.tap(startStop);
      await tester.pump();
      await tester.pump();
      expect(status(tester), 'Camera permission denied');
      expect(cam.bound, isFalse);
      expect(cam.stopCalls, 1);
      expect(preview, findsNothing);
      await unmount(tester);
    });

    testWidgets('camera start failure is shown and releases the camera', (
      tester,
    ) async {
      final cam = FakeCamera()
        ..startError = const CameraGatewayException('camera_unavailable');
      await pumpApp(tester, camera: cam);
      await tester.tap(startStop);
      await tester.pump();
      await tester.pump();
      expect(status(tester), 'Camera error');
      expect(cam.bound, isFalse);
      expect(cam.stopCalls, 1);
      expect(preview, findsNothing);
      await unmount(tester);
    });

    testWidgets('diagnostics failure stops the session', (tester) async {
      final cam = FakeCamera();
      await pumpApp(tester, camera: cam);
      await tester.tap(startStop);
      await tester.pump();
      await tester.pump();
      cam.pollError = const CameraGatewayException('lost');
      await tester.pump(_poll);
      await tester.pump();
      expect(status(tester), 'Camera error');
      expect(cam.bound, isFalse);
      await unmount(tester);
    });

    testWidgets('native preview ending on its own is reported', (tester) async {
      final cam = FakeCamera();
      await pumpApp(tester, camera: cam);
      await tester.tap(startStop);
      await tester.pump();
      await tester.pump();
      cam.diagnostics = const CameraDiagnostics(); // previewStreaming: false
      await tester.pump(_poll);
      await tester.pump();
      expect(status(tester), 'Camera error');
      expect(preview, findsNothing);
      await unmount(tester);
    });

    testWidgets('only one diagnostics poll is in flight', (tester) async {
      final cam = FakeCamera()..pollGate = Completer<CameraDiagnostics>();
      await pumpApp(tester, camera: cam);
      await tester.tap(startStop);
      await tester.pump();
      await tester.pump();
      await tester.pump(_poll * 5);
      expect(cam.pollCalls, 1);
      cam.pollGate!.complete(const CameraDiagnostics(analyzedFrames: 3));
      await tester.pump();
      await unmount(tester);
    });
  });

  group('analyzer stats visibility', () {
    final stats = find.byKey(const Key('analyzer-stats'));
    String statsText(WidgetTester tester) => tester.widget<Text>(stats).data!;

    testWidgets('unavailable values render n/a, never zero', (tester) async {
      final cam = FakeCamera()
        ..diagnostics = const CameraDiagnostics(previewStreaming: true);
      await pumpApp(tester, camera: cam);
      await tester.tap(startStop);
      await tester.pump();
      await tester.pump();
      await tester.pump(_poll);
      await tester.pump();
      expect(
        statsText(tester),
        'Analyzer n/a/s · callback ms last n/a mean n/a max n/a p50 n/a p95 n/a '
        '(n=0) · dropped n/a',
      );
      await unmount(tester);
    });

    testWidgets('available values are shown and cleared on Stop', (
      tester,
    ) async {
      final cam = FakeCamera()
        ..diagnostics = const CameraDiagnostics(
          analyzedFrames: 40,
          width: 640,
          height: 480,
          previewStreaming: true,
          analysisFps: 4.96,
          callbackLastMs: 0.1,
          callbackMeanMs: 0.25,
          callbackMaxMs: 1.5,
          callbackP50Ms: 0.2,
          callbackP95Ms: 1.2,
          latencySamples: 32,
        );
      await pumpApp(tester, camera: cam);
      await tester.tap(startStop);
      await tester.pump();
      await tester.pump();
      await tester.pump(_poll);
      await tester.pump();
      expect(
        statsText(tester),
        'Analyzer 5.0/s · callback ms last 0.10 mean 0.25 max 1.50 p50 0.20 p95 1.20 '
        '(n=32) · dropped n/a',
      );
      await tester.tap(startStop);
      await tester.pump();
      await tester.pump();
      expect(stats, findsNothing);
      await unmount(tester);
    });
  });

  group('pending start dismissal', () {
    testWidgets(
      'Stop while the native start is pending cannot be resurrected',
      (tester) async {
        final cam = FakeCamera()..startGate = Completer<void>();
        final (controller, _, _) = await pumpApp(tester, camera: cam);
        await tester.tap(startStop);
        await tester.pump();
        expect(status(tester), 'Starting');
        expect(preview, findsOneWidget);
        expect(find.text('Stop'), findsOneWidget);

        await tester.tap(startStop); // dismiss the pending start
        await tester.pump();
        await tester.pump();
        expect(status(tester), 'Ready');
        expect(preview, findsNothing);

        cam.startGate!.complete(); // late completion of the stale start
        await tester.pump();
        await tester.pump(_poll * 3);
        expect(status(tester), 'Ready');
        expect(controller.phase, Phase.idle);
        expect(preview, findsNothing);
        expect(cam.bound, isFalse);
        expect(cam.pollCalls, 0);
        await unmount(tester);
      },
    );

    testWidgets('Stop while the permission prompt is pending', (tester) async {
      final cam = FakeCamera()..permissionGate = Completer<bool>();
      await pumpApp(tester, camera: cam);
      await tester.tap(startStop);
      await tester.pump();
      await tester.tap(startStop);
      await tester.pump();
      await tester.pump();
      cam.permissionGate!.complete(true);
      await tester.pump();
      await tester.pump(_poll * 2);
      expect(status(tester), 'Ready');
      expect(cam.startCalls, 0);
      expect(cam.bound, isFalse);
      await unmount(tester);
    });

    testWidgets('a stale start never overrides a newer one', (tester) async {
      final first = Completer<void>();
      final cam = FakeCamera()..startGate = first;
      await pumpApp(tester, camera: cam);
      await tester.tap(startStop);
      await tester.pump();
      await tester.tap(startStop); // stop
      await tester.pump();
      await tester.pump();

      cam.startGate = null;
      await tester.tap(startStop); // second start succeeds immediately
      await tester.pump();
      await tester.pump();
      expect(status(tester), 'Running');

      first.complete(); // first start's late completion
      await tester.pump();
      await tester.pump();
      expect(status(tester), 'Running');
      expect(cam.bound, isTrue);
      await unmount(tester);
    });

    testWidgets('disposing the page while start is pending is safe', (
      tester,
    ) async {
      final cam = FakeCamera()..startGate = Completer<void>();
      await pumpApp(tester, camera: cam);
      await tester.tap(startStop);
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      expect(cam.stopCalls, 1);

      cam.startGate!.complete();
      await tester.pump(_poll * 3);
      expect(cam.bound, isFalse);
      expect(cam.pollCalls, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('backgrounding while start is pending stops it', (
      tester,
    ) async {
      final cam = FakeCamera()..startGate = Completer<void>();
      await pumpApp(tester, camera: cam);
      await tester.tap(startStop);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      await tester.pump();
      expect(status(tester), 'Ready');
      cam.startGate!.complete();
      await tester.pump(_poll * 2);
      expect(status(tester), 'Ready');
      expect(cam.bound, isFalse);
      await unmount(tester);
    });
  });

  group('app lifecycle', () {
    testWidgets('inactive keeps running (permission dialog), paused stops', (
      tester,
    ) async {
      final cam = FakeCamera();
      await pumpApp(tester, camera: cam);
      await tester.tap(startStop);
      await tester.pump();
      await tester.pump();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(status(tester), 'Running');

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      await tester.pump();
      expect(status(tester), 'Ready');
      expect(cam.bound, isFalse);

      // Resuming never restarts the camera by itself.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(_poll * 2);
      expect(status(tester), 'Ready');
      expect(cam.startCalls, 1);
      await unmount(tester);
    });
  });

  group('synthetic replay', () {
    testWidgets('lists candidates, Stop clears them', (tester) async {
      final (_, _, rep) = await pumpApp(tester);
      expect(find.text('Left to right'), findsNothing);
      await tester.tap(replayButton);
      await tester.pump();
      await tester.pump();
      expect(rep.replayCalls, 1);
      expect(find.text('Left to right'), findsOneWidget);
      expect(find.text('Synthetic candidate · 0.3–0.6 s'), findsOneWidget);

      await tester.tap(startStop);
      await tester.pump();
      await tester.pump();
      expect(find.text('Left to right'), findsOneWidget); // Start keeps it
      await tester.tap(startStop);
      await tester.pump();
      await tester.pump();
      expect(find.text('Left to right'), findsNothing); // Stop clears it
      await unmount(tester);
    });

    testWidgets('a replay finishing after Stop does not repopulate', (
      tester,
    ) async {
      final rep = FakeReplay()..gate = Completer<List<Candidate>>();
      await pumpApp(tester, replay: rep);
      await tester.tap(startStop);
      await tester.pump();
      await tester.pump();
      await tester.tap(replayButton);
      await tester.pump();
      await tester.tap(startStop); // stop
      await tester.pump();
      await tester.pump();
      rep.gate!.complete(rep.result);
      await tester.pump();
      expect(find.text('Left to right'), findsNothing);
      await unmount(tester);
    });

    testWidgets('list is bounded', (tester) async {
      final rep = FakeReplay()
        ..result = [
          for (var i = 0; i < maxCandidates + 10; i++)
            Candidate(
              id: i,
              direction: CandidateDirection.rightToLeft,
              startMs: 0,
              endMs: 1,
              motionChecked: false,
            ),
        ];
      final (controller, _, _) = await pumpApp(tester, replay: rep);
      await tester.tap(replayButton);
      await tester.pump();
      await tester.pump();
      expect(controller.candidates, hasLength(maxCandidates));
      await unmount(tester);
    });

    testWidgets('replay failure is shown', (tester) async {
      await pumpApp(
        tester,
        replay: FakeReplay()..replayError = StateError('x'),
      );
      await tester.tap(replayButton);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('replay-error')), findsOneWidget);
      await unmount(tester);
    });
  });
}

class _SlowInit extends FakeReplay {
  _SlowInit(this.ready);
  final Future<void> ready;

  @override
  Future<void> init() => ready;
}
