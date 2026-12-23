import 'package:flutter/foundation.dart';
import 'package:openroadeye_bridge/openroadeye_bridge.dart';

import 'synthetic_fixture.dart';

/// Upper bound for the candidate list shown in the UI.
const int maxCandidates = 16;

enum CandidateDirection { leftToRight, rightToLeft }

/// A visual candidate from a synthetic replay. Never a legal determination.
@immutable
class Candidate {
  const Candidate({
    required this.id,
    required this.direction,
    required this.startMs,
    required this.endMs,
    required this.motionChecked,
  });

  final int id;
  final CandidateDirection direction;
  final int startMs;
  final int endMs;
  final bool motionChecked;

  @override
  bool operator ==(Object other) =>
      other is Candidate &&
      other.id == id &&
      other.direction == direction &&
      other.startMs == startMs &&
      other.endMs == endMs &&
      other.motionChecked == motionChecked;

  @override
  int get hashCode => Object.hash(id, direction, startMs, endMs, motionChecked);
}

/// Source of synthetic candidates. The production implementation calls the
/// native Rust core (#19); widget tests may substitute a fake.
abstract class ReplayEngine {
  Future<void> init();
  Future<List<Candidate>> replaySynthetic();
}

/// Uses the real `openroadeye_bridge` native library.
class BridgeReplayEngine implements ReplayEngine {
  BridgeReplayEngine({
    this.libraryPath,
    this.processSymbols = false,
    this.jsonl = syntheticSolidCrossingJsonl,
  });

  /// Explicit library path. Null uses the platform default loader (Android:
  /// `libopenroadeye_mobile.so` from jniLibs).
  final String? libraryPath;

  /// True when the Rust library is statically linked into the executable
  /// (iOS): symbols are resolved from the process, not a file.
  final bool processSymbols;
  final String jsonl;

  // The generated bridge is initialised once per process.
  static Future<void>? _initialised;

  @override
  Future<void> init() async {
    final pending = _initialised ??= initOpenRoadEyeBridge(
      libraryPath: libraryPath,
      processSymbols: processSymbols,
    );
    try {
      await pending;
    } catch (_) {
      if (identical(_initialised, pending)) _initialised = null;
      rethrow;
    }
  }

  @override
  Future<List<Candidate>> replaySynthetic() async {
    final events = await replay(jsonl: jsonl);
    final nsPerMs = BigInt.from(1000000);
    return events
        .take(maxCandidates)
        .map(
          (e) => Candidate(
            id: e.eventId.toInt(),
            direction: e.direction == CrossingDirection.leftToRight
                ? CandidateDirection.leftToRight
                : CandidateDirection.rightToLeft,
            startMs: (e.startNs ~/ nsPerMs).toInt(),
            endMs: (e.endNs ~/ nsPerMs).toInt(),
            motionChecked: e.motionChecked,
          ),
        )
        .toList(growable: false);
  }
}
