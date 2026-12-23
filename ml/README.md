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

Not covered: real dataset schema mapping (after #35), vehicle association accuracy (needs box labels), grouped bootstrap intervals, and real holdout measurement (#39).
