# Shared core (contract v1)

Status: first implementation of the proposal in [ARCHITECTURE.md](ARCHITECTURE.md), tested on synthetic input only. Thresholds are untuned. It has not processed camera or road data, and its output is a visual candidate, never a legal determination.

## Replay format
JSON Lines. The first line is `{"contract_version":1}`. Each later line is one frame: `frame_seq`, `capture_ns` (both strictly increasing), `vehicles` (`bbox` as `[left, top, right, bottom]`, `confidence`), `lanes` (`points` with increasing y, `kind` of `solid|dashed|unknown`, `confidence`) and optional `motion.yaw_rate_rad_s`. Coordinates are normalized to [0, 1]. Unknown fields are rejected, so plate or location data cannot be slipped into a fixture.

## Behaviour
A candidate needs one vehicle identity to be stable on one side of one solid line, then stable on the other side. Contested vehicle or line associations, line kind changes, gaps over 800 ms and own turns above the yaw limit discard history. Without motion samples the event is marked `motion_checked: false`.

## Session lifecycle and errors
`Session::start(header)` performs the version handshake (`{"contract_version":1}`) and `feed_line` / `feed` consume frames; `stop` is idempotent and discards all history. Every JSON record is limited to `MAX_LINE_BYTES` (128 KiB, counted in UTF-8 bytes; exactly that many is accepted, one more is rejected) and checked before parsing. Errors are `unsupported_version`, `invalid_observation` (malformed, unknown field, out of range, oversized), `stale_frame` (non-increasing `frame_seq` or `capture_ns`) and `closed_session` (any feed after `stop`). A rejected record leaves the session unchanged, so a corrected frame with the same sequence number can be retried. A new session starts with no tracks, lines or sequence state. Python exposes this as `openroadeye.Session(header)` with `feed_json`, `stop` and `closed`; errors the Rust core returns for valid Python `str` input (UTF-8 encodable) are `ValueError` carrying the code above; PyO3 argument conversion failures (non-`str` values, lone surrogates) are raised before the contract applies and carry no contract code.

## Capture metadata and diagnostics
The header may add `session_id` (1 to 64 ASCII letters, digits or `-`; random and ephemeral) and `capture` (`width`, `height`, `rotation_deg` of 0/90/180/270, `mirrored: false`). A frame may repeat `capture`; it must match the header, otherwise it is `invalid_observation` and the caller starts a new session. Both fields are optional, so existing version 1 input is unchanged. Older builds reject the new fields as unknown, so a producer should send them only to a core that has them. Crop transforms are not described.

`Session::stats()` (Python `stats_json`) returns aggregate counts: accepted, rejected (invalid, stale), events, frames without motion and frames without a confident solid line (unknown, not negative). Events are returned by each feed call, so there is no result queue. `Session::session_id()` (Python `session_id`, Dart `sessionId`) returns the header label or none; stats survive `stop`. Dart exposes the same counters as the synchronous `stats` getter (`SessionStats`, BigInt counts). Event records are unchanged; `motion_checked` remains the only basis flag and there is no confidence value.

## Run
```sh
cargo test
python3 fixtures/generate.py
cd crates/python_bridge && uv sync && uv run pytest
```

## Flutter/Dart bridge (#10)
`crates/mobile_bridge` (crate `openroadeye-mobile`, cdylib `libopenroadeye_mobile`) wraps the core with `flutter_rust_bridge` **2.13.0**, pinned identically in the crate (`=2.13.0`), `packages/openroadeye_bridge/pubspec.yaml` and the codegen binary (the tool refuses to run on a different version). `packages/openroadeye_bridge` is a plain reusable Flutter package (no UI, camera, platform folders or app); #11 consumes it. The hand-written API is only `crates/mobile_bridge/src/api.rs`; `src/frb_generated.rs` and `lib/src/rust/*.dart` are generated, committed and must not be edited. There is no hand-written `unsafe`.

Dart surface: `initOpenRoadEyeBridge({libraryPath})`, `replay(jsonl:)`, `BridgeSession.newSession(headerJson:)` (sync), `feed(frameJson:)`, `stop()`, `isClosed`, `dispose()`; results are `RoadEvent` (BigInt ids/timestamps) and errors are thrown `BridgeError` values (`unsupportedVersion`, `invalidObservation`, `staleFrame`, `closedSession`). Same JSON Lines text as Rust/Python; no frames or pixels cross the boundary. Rust panics are caught by the generated glue and become a Dart `PanicException`. `RoadEvent.motionChecked` is the existing core flag, i.e. a bounded evidence flag meaning "a motion sample accompanied the confirming frame"; it is not a calibrated probability. The shared wire output is unchanged. A confidence value or quality flags need a separate documented contract change (not done here).

```sh
cargo build --locked -p openroadeye-mobile          # native library -> target/debug/libopenroadeye_mobile.so
cd packages/openroadeye_bridge && flutter pub get && flutter test   # needs the library built first
```
Native library load: tests load `../../target/debug/libopenroadeye_mobile.so`, or the path in `OPENROADEYE_BRIDGE_LIB`; a missing library fails the test run. Apps pass an explicit path or rely on the platform default loader. The tests run every `fixtures/replay/*.jsonl` through `replay` and through a `BridgeSession` fed line by line, compare directions to `expected.json` (the golden shared with Rust and Python) and check replay==session, motion flag, bad input and retry, exact line cap, stale frames, stop idempotence, closed sessions and session independence. They run on a Linux desktop host only; Android/iOS packaging of the library is #11/#14.

Regeneration (needs `flutter_rust_bridge_codegen` 2.13.0 and `flutter` on `PATH`; run from anywhere): `bash packages/openroadeye_bridge/tool/generate.sh`, then rebuild and test. Output is deterministic (re-running produced identical files). Web glue is disabled (`--no-web`).

Boundary timing (optional, local, not a CI gate): `cargo build --locked --release -p openroadeye-mobile` then `flutter test tool/boundary_timing.dart` in the package. It times the Dart `feed` round trip on one synthetic frame (1 vehicle, 1 lane). A single desktop run gave a median of about 0.17 ms and p95 about 0.21 ms (release build, unspecified Linux desktop; not a phone result and not evidence for the real-time target).

## Not implemented yet
`unavailable_runtime`, device and stage timing, event confidence values and quality flags beyond `motionChecked`, crop transforms, Android/iOS library packaging. The core does not detect camera motion by itself when no motion sample is given; a marking that moves slowly with the camera is handled only by comparing vehicle and marking positions in the same frame.
