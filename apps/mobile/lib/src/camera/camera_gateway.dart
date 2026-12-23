import 'package:flutter/widgets.dart';

/// Upper bounds applied to every value that crosses the platform boundary.
const int maxDiagnosticCount = 0x7fffffff;
const int maxDiagnosticDimension = 16384;
const double maxDiagnosticFps = 1000;
const double maxDiagnosticMillis = 60000;
const int maxLatencySamples = 1024;

/// Small, bounded metadata describing the native camera session.
///
/// No pixels, frames or image buffers ever cross into Dart; only these counts.
///
/// `null` for [analysisFps] and the `callback*Ms` values means *unavailable*
/// (not enough samples, or the platform cannot observe it); it is never zero.
/// Dropped-frame and camera-receive counts are deliberately absent: CameraX
/// exposes neither for `STRATEGY_KEEP_ONLY_LATEST`.
@immutable
class CameraDiagnostics {
  const CameraDiagnostics({
    this.analyzedFrames = 0,
    this.width = 0,
    this.height = 0,
    this.previewStreaming = false,
    this.analysisFps,
    this.callbackLastMs,
    this.callbackMeanMs,
    this.callbackMaxMs,
    this.callbackP50Ms,
    this.callbackP95Ms,
    this.latencySamples = 0,
  });

  /// Defensive parse of a platform reply. Unknown keys and wrong types are
  /// ignored, numbers are clamped to sane ranges.
  factory CameraDiagnostics.fromMap(Map<Object?, Object?>? map) {
    int bounded(Object? v, int max) =>
        v is num && v.isFinite ? v.toInt().clamp(0, max) : 0;
    double? optional(Object? v, double max) =>
        v is num && v.isFinite ? v.toDouble().clamp(0.0, max) : null;
    if (map == null) return const CameraDiagnostics();
    final samples = bounded(map['latencySamples'], maxLatencySamples);
    // Latency values without any sample would be invented; drop them.
    double? latency(String key) =>
        samples > 0 ? optional(map[key], maxDiagnosticMillis) : null;
    return CameraDiagnostics(
      analyzedFrames: bounded(map['analyzedFrames'], maxDiagnosticCount),
      width: bounded(map['width'], maxDiagnosticDimension),
      height: bounded(map['height'], maxDiagnosticDimension),
      previewStreaming: map['previewStreaming'] == true,
      analysisFps: optional(map['analysisFps'], maxDiagnosticFps),
      callbackLastMs: latency('callbackLastMs'),
      callbackMeanMs: latency('callbackMeanMs'),
      callbackMaxMs: latency('callbackMaxMs'),
      callbackP50Ms: latency('callbackP50Ms'),
      callbackP95Ms: latency('callbackP95Ms'),
      latencySamples: samples,
    );
  }

  final int analyzedFrames;
  final int width;
  final int height;
  final bool previewStreaming;

  /// Analyzer callbacks per second over a bounded rolling window of recent
  /// callbacks. Not a camera receive rate.
  final double? analysisFps;

  /// Time spent inside the native analyzer callback (last, mean, max, p50 and p95 over the
  /// rolling window). Not capture-to-result, end-to-end or model latency.
  final double? callbackLastMs;
  final double? callbackMeanMs;
  final double? callbackMaxMs;
  final double? callbackP50Ms;
  final double? callbackP95Ms;

  /// Number of callbacks currently in the rolling window.
  final int latencySamples;

  @override
  bool operator ==(Object other) =>
      other is CameraDiagnostics &&
      other.analyzedFrames == analyzedFrames &&
      other.width == width &&
      other.height == height &&
      other.previewStreaming == previewStreaming &&
      other.analysisFps == analysisFps &&
      other.callbackLastMs == callbackLastMs &&
      other.callbackMeanMs == callbackMeanMs &&
      other.callbackMaxMs == callbackMaxMs &&
      other.callbackP50Ms == callbackP50Ms &&
      other.callbackP95Ms == callbackP95Ms &&
      other.latencySamples == latencySamples;

  @override
  int get hashCode => Object.hash(
    analyzedFrames,
    width,
    height,
    previewStreaming,
    analysisFps,
    callbackLastMs,
    callbackMeanMs,
    callbackMaxMs,
    callbackP50Ms,
    callbackP95Ms,
    latencySamples,
  );
}

/// Failure reported by a platform camera implementation.
class CameraGatewayException implements Exception {
  const CameraGatewayException(this.code);
  final String code;

  @override
  String toString() => 'CameraGatewayException($code)';
}

/// Platform-agnostic camera boundary. Android implements it with CameraX; a
/// Swift/AVFoundation implementation (#14) can implement the same contract.
///
/// Contract:
///  * The native side owns the camera and every frame. The preview is a
///    native view; Dart receives only [CameraDiagnostics].
///  * [start] and [stop] may be called in any order and any number of times.
///    [stop] is idempotent and cancels a pending [start]; a cancelled start
///    must complete with a [CameraGatewayException] and must never bind the
///    camera afterwards.
///  * No audio, storage, network or background capture.
abstract class CameraGateway {
  /// Whether this platform has a camera implementation.
  Future<bool> isSupported();

  /// Prompts for camera permission when needed. Returns whether it is granted.
  Future<bool> requestPermission();

  Future<void> start();

  Future<void> stop();

  /// Latest bounded counters (polled; there is no per-frame callback).
  Future<CameraDiagnostics> pollDiagnostics();

  /// Native preview view. Only built while a session is starting or running.
  Widget buildPreview(BuildContext context);
}

/// Used where no camera implementation exists (for example iOS before #14).
class UnsupportedCameraGateway implements CameraGateway {
  const UnsupportedCameraGateway();

  @override
  Future<bool> isSupported() async => false;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> start() =>
      Future<void>.error(const CameraGatewayException('unsupported'));

  @override
  Future<void> stop() async {}

  @override
  Future<CameraDiagnostics> pollDiagnostics() async =>
      const CameraDiagnostics();

  @override
  Widget buildPreview(BuildContext context) => const SizedBox.shrink();
}
