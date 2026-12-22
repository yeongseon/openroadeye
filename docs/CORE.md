# Shared core (contract v1)

Status: first implementation of the proposal in [ARCHITECTURE.md](ARCHITECTURE.md), tested on synthetic input only. Thresholds are untuned. It has not processed camera or road data, and its output is a visual candidate, never a legal determination.

## Replay format
JSON Lines. The first line is `{"contract_version":1}`. Each later line is one frame: `frame_seq`, `capture_ns` (both strictly increasing), `vehicles` (`bbox` as `[left, top, right, bottom]`, `confidence`), `lanes` (`points` with increasing y, `kind` of `solid|dashed|unknown`, `confidence`) and optional `motion.yaw_rate_rad_s`. Coordinates are normalized to [0, 1]. Unknown fields are rejected, so plate or location data cannot be slipped into a fixture.

## Behaviour
A candidate needs one vehicle identity to be stable on one side of one solid line, then stable on the other side. Contested vehicle or line associations, line kind changes, gaps over 800 ms and own turns above the yaw limit discard history. Without motion samples the event is marked `motion_checked: false`.

## Run
```sh
cargo test
python3 fixtures/generate.py
cd crates/python_bridge && uv sync && uv run pytest
```

## Not implemented yet
Flutter binding (`flutter_rust_bridge`), Dart replay, boundary overhead measurement, event confidence and quality flags, session identifiers and capture transform, aggregate metrics. The core does not detect camera motion by itself when no motion sample is given; a marking that moves slowly with the camera is handled only by comparing vehicle and marking positions in the same frame.
