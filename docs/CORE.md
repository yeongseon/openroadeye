# Shared core (contract v1)

Status: first implementation of the proposal in [ARCHITECTURE.md](ARCHITECTURE.md), tested on synthetic input only. Thresholds are untuned. It has not processed camera or road data, and its output is a visual candidate, never a legal determination.

## Replay format
JSON Lines. The first line is `{"contract_version":1}`. Each later line is one frame: `frame_seq`, `capture_ns` (both strictly increasing), `vehicles` (`bbox` as `[left, top, right, bottom]`, `confidence`), `lanes` (`points` with increasing y, `kind` of `solid|dashed|unknown`, `confidence`) and optional `motion.yaw_rate_rad_s`. Coordinates are normalized to [0, 1]. Unknown fields are rejected, so plate or location data cannot be slipped into a fixture.

## Behaviour
A candidate needs one vehicle identity to be stable on one side of one solid line, then stable on the other side. Contested vehicle or line associations, line kind changes, gaps over 800 ms and own turns above the yaw limit discard history. Without motion samples the event is marked `motion_checked: false`.

## Session lifecycle and errors
`Session::start(header)` performs the version handshake (`{"contract_version":1}`) and `feed_line` / `feed` consume frames; `stop` is idempotent and discards all history. Every JSON record is limited to `MAX_LINE_BYTES` (128 KiB, counted in UTF-8 bytes; exactly that many is accepted, one more is rejected) and checked before parsing. Errors are `unsupported_version`, `invalid_observation` (malformed, unknown field, out of range, oversized), `stale_frame` (non-increasing `frame_seq` or `capture_ns`) and `closed_session` (any feed after `stop`). A rejected record leaves the session unchanged, so a corrected frame with the same sequence number can be retried. A new session starts with no tracks, lines or sequence state. Python exposes this as `openroadeye.Session(header)` with `feed_json`, `stop` and `closed`; errors the Rust core returns for valid Python `str` input (UTF-8 encodable) are `ValueError` carrying the code above; PyO3 argument conversion failures (non-`str` values, lone surrogates) are raised before the contract applies and carry no contract code.

## Run
```sh
cargo test
python3 fixtures/generate.py
cd crates/python_bridge && uv sync && uv run pytest
```

## Not implemented yet
Flutter binding (`flutter_rust_bridge`; no Flutter SDK was used for this slice), Dart replay, `poll_results` and bounded result queues, `unavailable_runtime`, boundary overhead measurement, event confidence and quality flags, session identifiers and capture transform, aggregate metrics. The core does not detect camera motion by itself when no motion sample is given; a marking that moves slowly with the camera is handled only by comparing vehicle and marking positions in the same frame.
