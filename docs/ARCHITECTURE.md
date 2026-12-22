# Cross-platform architecture

The Java Android app is the comparison baseline. The [Flutter prototype](../apps/mobile/README.md) adds Android CameraX preview, bounded diagnostics and synthetic replay through the shared Rust library. The iOS AVFoundation binding (#14) is implemented as source and shares the Android MethodChannel protocol; it has not yet been compiled or run on a Mac. Physical-device gates remain open for both platforms.

## Context and boundaries

```mermaid
flowchart TD
    Cam[Native camera source] --> Native[Native bounded perception worker]
    Native --> Preview[Platform preview texture]
    Native --> Infer[Native model runtime]
    Infer --> Obs[Versioned observations]
    Obs --> Core[Rust temporal perception and event core]
    Core --> Results[Sanitized results and diagnostics]
    Preview --> UI[Flutter shared UI]
    Results --> UI
    Fixture[Synthetic or approved local replay] --> Py[Python evaluation and training]
    Py -->|PyO3 replay| Core
    Py -->|Reviewed model artifacts| Infer
```

| Layer | Owns | Does not own |
| --- | --- | --- |
| Flutter | UI, settings, lifecycle orchestration, synthetic replay, presentation | infer on UI isolate, per-frame pixel transport, raw footage logs |
| Android native | CameraX, Kotlin/Java adapter, orientation, preview, runtime, clock, safe resource release | duplicate event logic |
| iOS native | AVFoundation, Swift adapter, preview, clock, interruptions, runtime | duplicate event logic |
| Rust core | observations, tracking and identity continuity from detections, lane geometry, temporal crossing policy, diagnostics, replay | UI, camera SDK, platform inference, legal verdicts, network/files by default |
| Python | uv environment, data adapters, training, model conversion, evaluation via same Rust core | mobile app execution |
| Inference runtime | camera frame to model inputs, detector and lane outputs, optional OCR backend | reporting or storage |

Proposed bindings: flutter_rust_bridge for session/replay/summary API and PyO3 with maturin for offline evaluation. Platform camera workers pass compact structured observations to one core handle via narrow native ABI (JNI on Android / C ABI on iOS, or a verified generated binding). The Flutter bridge must not marshal full frames each cycle. One native worker owns the active engine session; no concurrent mutable handles. Flutter receives bounded results, not a second copy of raw observations if avoidable. The integration spike must demonstrate handle ownership and shutdown before expanding. Use runtime wrappers rather than reimplementing ML kernels; C/C++ dependencies may remain behind native runtimes.

## Future source tree (not created by this design)
```text
app/                      # preserve current Java Android PoC initially
apps/mobile/              # Flutter app, android/ and ios/ platform targets
crates/core/              # one initial Rust crate
crates/mobile_bridge/     # native + Flutter interfaces
crates/python_bridge/     # PyO3 replay/metrics bindings
ml/                       # uv project, training, export, evaluation
fixtures/                 # synthetic reusable input and expected output
models/                   # manifests, model cards; approved assets separately
docs/                     # one canonical design
```
Create additional vision/tracking crates only when an actual boundary or dependency warrants it. Do not move root Gradle files until the existing baseline builds and the new path is documented.

## Contract v1 proposal
- Session: random ephemeral session_id, contract_version, immutable configuration, model/runtime identifiers, capture transform, no wall-clock/GPS/device ID. New session on camera restart/geometry change; no cross-session track identity.
- FrameMeta: frame_seq increasing u64, monotonic capture_ns relative to session start (nonnegative u64), width/height, rotation, mirror and crop transform. Canonical oriented unmirrored image normalized x,y in [0,1], origin top-left. Detections and lane points must refer to same frame or explicitly aligned timestamp; reject stale or incompatible transforms.
- Observation: ordered vehicle boxes/classes/confidence, lane polylines (solid/dashed/unknown plus confidence and visibility), optional calibrated motion sample/time/quality. Bounding boxes are not ground truth tyre positions; use a conservative road contact proxy and uncertainty margin. Validate finite numbers/range and input limits. Tracking IDs are session-scoped; reset on ambiguous association or prolonged occlusion. A missing inference is not a negative detection.
- Event: schema_version, random session-local event_id, track_id, type=solid_line_crossing_candidate, start_ns/end_ns, direction in image/road-aligned coordinates, confidence/basis, quality flags, decision=candidate/uncertain, model/config version. No plate string, GPS, permanent ID or legal classification in public event fixtures. Optional OCR text is ephemeral UI-only result linked to the same track/event; never an event detector input, never part of diagnostic export.
- Bridge methods: create_session(config), feed_observation(handle, observation), poll_results(handle), stop_session(handle), replay(fixture), aggregate_metrics(handle). Async bounded queues and explicit errors: unsupported_version, invalid_observation, stale_frame, unavailable_runtime, closed_session. Stop idempotent, release camera and buffers before handle disposal. No panics unwind across FFI.
- Replay fixture: JSON Lines, versioned header + monotonic observations + expected event sequence/ranges. Synthetic identifiers only. Same fixture through Rust/Python/Dart; exact deterministic decisions, timestamps within declared tolerance for platform capture tests. Pin floating-point thresholds and comparison epsilon; platform inference itself is compared statistically, not expected bit-identical.

## Temporal rule
Use a stable track and same visible marking across multiple observations. Signed distance of a road contact proxy to that marking must change from a stable side to the opposite stable side beyond a configurable hysteresis margin. A plausible temporal trajectory and marking type are required. Never infer a solid marking from an occluded area. State machine: unobserved -> stable_side -> crossing_pending -> candidate (confirmed *visual motion*, not legal violation), or uncertain/reset on track switch, incompatible transform, long gap, poor visibility, camera motion/unknown line. Deduplicate same track/marking transitions; re-arm only after stable separation. Record unknown and rejected cases; do not fabricate a value when confidence is insufficient. Tune durations/thresholds only on training/validation groups; test on an untouched holdout.

## Real-time and failure architecture
- Camera preview may request 1080p/30 FPS; actual negotiated mode recorded. An analysis queue capacity 1 (latest frame) prevents unbounded latency; keep ordered analysis output and count drops. Release each native image in finally/RAII paths.
- Downscale detector and lane inputs to model-approved size, preserve original ROI only when required. Do not transfer high-res frames through Dart. Reuse buffers, profile copies, keep texture preview separate. Try CPU first; compare compatible delegates; fall back only when measured and indicate active mode.
- Start target 5 sustained analyzed FPS for 30 minutes (not preview FPS); target 10–15 only after measurements. p95 latency, stage timings, memory, thermal and battery measured together, not inferred from target rate.
- Optional OCR off by default, only on explicitly enabled candidate review and one associated ROI with bounded scheduling. No guessing, no identity persistence. Never block primary pipeline waiting for OCR.
- Motion fusion is an experiment: align native IMU monotonic timestamps, camera orientation and axis calibration; detect missing samples, mount change and drift. Compare camera-only vs compensated on identical clips/trips. When confidence is low abstain rather than label an event.
- Handle permission denial, interruptions, backgrounding, thermal pressure, model load errors, low memory and orientation changes by reducing work or stopping cleanly with visible status; never silently continue stale predictions. No background collection.
- Android and iOS may use different approved runtimes. Validate input color order, scaling, quantization and output mapping against golden vectors, then real-device metrics. An iOS simulator cannot prove camera or NPU performance.

## Migration gates
1. Build and install legacy prototype, record measurements (#2/#3).
2. Review this design (#9); implement Rust replay and binding contracts (#10).
3. Implement Flutter shell/native adapter, compare physical Android with baseline (#11); investigate iOS adapter concurrently (#14).
4. Qualify Korean data, compare model candidates and event metrics (#12/#13/#5/#4); no mandatory model training if rights or baseline evidence unavailable.
5. Release review (#8): Android physical validation minimum; iOS claim only after #14. No APK distribution, data release or transfer before rights review. If a gate fails, narrow scope explicitly or defer.
6. Local clip review is separate (#15).

See [ADR](ADR.md), [validation](VALIDATION_PLAN.md) and [privacy](PRIVACY.md).
