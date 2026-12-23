# Offline evaluation

Synthetic-only today. No dataset has been downloaded or used, and no accuracy claim follows from these numbers. Crossing decisions come from the shared Rust core through PyO3.

```sh
cd ml
uv sync
uv run pytest
uv run python synthetic/build_manifest.py
uv run openroadeye-eval synthetic/manifest.json --split all
```

A manifest (version 1) lists the source, a split seed and clips with `id`, `group` (trip or video), relative `replay` path, `sha256`, `normal_driving` and `truth` windows labelled `event` or `uncertain`. Splits are derived from the group and seed. Record `holdout_digest` before comparing models and pass it back with `--expect-holdout`.

Synthetic findings (not accuracy evidence): over all 13 fixtures the CLI reports 4 true positives, 1 missed, 0 false positives. The miss is the `duplicate` fixture's return crossing, which the core suppresses within its per-vehicle/line dedup window (a probe returned after 1 s of holding was suppressed, one after 2 s was reported). It is kept as truth, so it shows as a miss rather than being relabelled. Tests also pin that vehicles swapping sides or passing each other produce no crossing, that every fixture matches `fixtures/replay/expected.json`, and the false-alarms-per-hour arithmetic. A false alarm is any unmatched prediction (including duplicates); `false_alarms_per_hour` is `null` without normal-driving clips.

Not covered: real dataset schema mapping (after #35), vehicle association accuracy (needs box labels), grouped bootstrap intervals, and real holdout measurement (#39).
