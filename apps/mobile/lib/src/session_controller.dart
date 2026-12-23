import 'dart:async';

import 'package:flutter/foundation.dart';

import 'camera/camera_gateway.dart';
import 'replay/replay_engine.dart';

enum Phase { initializing, idle, starting, running, stopping, unsupported, error }

enum Failure { permissionDenied, cameraFailed }

/// Orchestrates one camera session at a time.
///
/// Every `start` takes a generation number. `stop`, a new `start`, a lifecycle
/// pause and `dispose` advance the generation, so a start that completes late
/// (permission prompt, native bind) can neither change state nor resurrect the
/// session. The native side enforces the same rule independently.
class SessionController extends ChangeNotifier {
  SessionController({
    required this.camera,
    required this.replayEngine,
    this.pollInterval = const Duration(seconds: 1),
  });

  final CameraGateway camera;
  final ReplayEngine replayEngine;
  final Duration pollInterval;

  Phase _phase = Phase.initializing;
  Failure? _failure;
  CameraDiagnostics _diagnostics = const CameraDiagnostics();
  List<Candidate> _candidates = const [];
  bool _bridgeReady = false;
  bool _bridgeFailed = false;
  bool _replaying = false;
  bool _replayFailed = false;

  int _generation = 0;
  int _replayEpoch = 0;
  bool _disposed = false;
  bool _polling = false;
  Timer? _timer;

  Phase get phase => _phase;
  Failure? get failure => _failure;
  CameraDiagnostics get diagnostics => _diagnostics;
  List<Candidate> get candidates => _candidates;
  bool get bridgeFailed => _bridgeFailed;
  bool get replaying => _replaying;
  bool get replayFailed => _replayFailed;

  bool get canStart => _phase == Phase.idle || _phase == Phase.error;
  bool get canStop => _phase == Phase.starting || _phase == Phase.running;
  bool get showPreview => canStop;
  bool get canReplay =>
      _bridgeReady &&
      !_replaying &&
      _phase != Phase.initializing &&
      _phase != Phase.stopping;

  bool _live(int generation) => !_disposed && generation == _generation;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> initialize() async {
    var supported = false;
    try {
      supported = await camera.isSupported();
    } catch (_) {}
    try {
      await replayEngine.init();
      _bridgeReady = true;
    } catch (_) {
      _bridgeFailed = true;
    }
    if (_disposed || _phase != Phase.initializing) return;
    _phase = supported ? Phase.idle : Phase.unsupported;
    _notify();
  }

  Future<void> start() async {
    if (!canStart) return;
    final generation = ++_generation;
    _failure = null;
    _phase = Phase.starting;
    _notify();
    try {
      final granted = await camera.requestPermission();
      if (!_live(generation)) return;
      if (!granted) {
        _fail(Failure.permissionDenied);
        return;
      }
      await camera.start();
      if (!_live(generation)) return;
      _phase = Phase.running;
      _notify();
      _startPolling(generation);
    } catch (e) {
      if (!_live(generation)) return;
      // Permission revoked between the check and the native start.
      _fail(
        e is CameraGatewayException && e.code == 'permission_denied'
            ? Failure.permissionDenied
            : Failure.cameraFailed,
      );
      unawaited(_stopCamera());
    }
  }

  Future<void> stop() async {
    if (!canStop && _phase != Phase.error) return;
    _generation++;
    _timer?.cancel();
    _timer = null;
    _clearEphemeral();
    _failure = null;
    _phase = Phase.stopping;
    _notify();
    await _stopCamera();
    if (_disposed || _phase != Phase.stopping) return;
    _phase = Phase.idle;
    _notify();
  }

  /// Called when the app leaves the foreground. No background capture.
  Future<void> onBackgrounded() => stop();

  Future<void> runReplay() async {
    if (!canReplay) return;
    final epoch = _replayEpoch;
    _replaying = true;
    _replayFailed = false;
    _notify();
    try {
      final result = await replayEngine.replaySynthetic();
      if (!_disposed && epoch == _replayEpoch) {
        _candidates = List.unmodifiable(result.take(maxCandidates));
      }
    } catch (_) {
      if (!_disposed && epoch == _replayEpoch) _replayFailed = true;
    } finally {
      _replaying = false;
      _notify();
    }
  }

  void _clearEphemeral() {
    _replayEpoch++;
    _candidates = const [];
    _diagnostics = const CameraDiagnostics();
    _replayFailed = false;
  }

  void _fail(Failure failure) {
    _timer?.cancel();
    _timer = null;
    _clearEphemeral();
    _failure = failure;
    _phase = Phase.error;
    _notify();
  }

  Future<void> _stopCamera() async {
    try {
      await camera.stop();
    } catch (_) {}
  }

  void _startPolling(int generation) {
    _timer?.cancel();
    _timer = Timer.periodic(pollInterval, (_) async {
      // At most one poll in flight; a slow platform never builds a backlog.
      if (_polling || !_live(generation)) return;
      _polling = true;
      try {
        final next = await camera.pollDiagnostics();
        if (_live(generation) && _phase == Phase.running) {
          if (next.previewStreaming) {
            _diagnostics = next;
            _notify();
          } else {
            // The native session ended on its own (detached, camera lost):
            // never keep showing a running state for a dead preview.
            _fail(Failure.cameraFailed);
            unawaited(_stopCamera());
          }
        }
      } catch (_) {
        if (_live(generation)) {
          _fail(Failure.cameraFailed);
          unawaited(_stopCamera());
        }
      } finally {
        _polling = false;
      }
    });
  }

  @override
  void dispose() {
    final wasActive = _phase == Phase.starting ||
        _phase == Phase.running ||
        _phase == Phase.stopping;
    _disposed = true;
    _generation++;
    _replayEpoch++;
    _timer?.cancel();
    _timer = null;
    if (wasActive) unawaited(_stopCamera());
    super.dispose();
  }
}
