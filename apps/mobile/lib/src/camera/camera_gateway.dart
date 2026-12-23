import 'package:flutter/widgets.dart';

/// Upper bounds applied to every value that crosses the platform boundary.
const int maxDiagnosticCount = 0x7fffffff;
const int maxDiagnosticDimension = 16384;

/// Small, bounded metadata describing the native camera session.
///
/// No pixels, frames or image buffers ever cross into Dart; only these counts.
@immutable
class CameraDiagnostics {
  const CameraDiagnostics({
    this.analyzedFrames = 0,
    this.width = 0,
    this.height = 0,
    this.previewStreaming = false,
  });

  /// Defensive parse of a platform reply. Unknown keys and wrong types are
  /// ignored, numbers are clamped to sane ranges.
  factory CameraDiagnostics.fromMap(Map<Object?, Object?>? map) {
    int bounded(Object? v, int max) =>
        v is num && v.isFinite ? v.toInt().clamp(0, max) : 0;
    if (map == null) return const CameraDiagnostics();
    return CameraDiagnostics(
      analyzedFrames: bounded(map['analyzedFrames'], maxDiagnosticCount),
      width: bounded(map['width'], maxDiagnosticDimension),
      height: bounded(map['height'], maxDiagnosticDimension),
      previewStreaming: map['previewStreaming'] == true,
    );
  }

  final int analyzedFrames;
  final int width;
  final int height;
  final bool previewStreaming;

  @override
  bool operator ==(Object other) =>
      other is CameraDiagnostics &&
      other.analyzedFrames == analyzedFrames &&
      other.width == width &&
      other.height == height &&
      other.previewStreaming == previewStreaming;

  @override
  int get hashCode =>
      Object.hash(analyzedFrames, width, height, previewStreaming);
}

/// Failure reported by a platform camera implementation.
class CameraGatewayException implements Exception {
  const CameraGatewayException(this.code);
  final String code;

  @override
  String toString() => 'CameraGatewayException($code)';
}

/// Platform-agnostic camera boundary. Android implements it with CameraX and
/// iOS with AVFoundation, both over the shared `ChannelCameraGateway`
/// MethodChannel protocol.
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

/// Used where no camera implementation exists (web and desktop).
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
