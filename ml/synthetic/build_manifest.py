"""Builds a manifest over the shared synthetic replay fixtures (not real data)."""

import hashlib
import json
import shutil
from pathlib import Path

HERE = Path(__file__).parent
FIXTURES = HERE.parents[1] / "fixtures" / "replay"
# Truth windows are written from the generator's intent, not from engine output.
TRUTH = {
    "solid_crossing": [("left_to_right", 200_000_000, 800_000_000)],
    "solid_crossing_reverse": [("right_to_left", 200_000_000, 800_000_000)],
    "dropped_frames": [("left_to_right", 600_000_000, 2_400_000_000)],
    "duplicate": [("left_to_right", 200_000_000, 800_000_000),
                  ("right_to_left", 1_000_000_000, 1_600_000_000)],
    "double_solid_narrow": [("left_to_right", 200_000_000, 1_000_000_000)],
    "double_solid_wide": [("left_to_right", 200_000_000, 1_000_000_000)],
    "solid_then_dashed": [("left_to_right", 200_000_000, 1_000_000_000)],
}


def main():
    out = HERE / "replay"
    out.mkdir(exist_ok=True)
    clips = []
    for source in sorted(FIXTURES.glob("*.jsonl")):
        name = source.stem
        shutil.copyfile(source, out / source.name)
        truth = [dict(label="event", direction=d, start_ns=s, end_ns=e)
                 for d, s, e in TRUTH.get(name, [])]
        clips.append({"id": name, "group": name, "replay": f"replay/{source.name}",
                      "sha256": hashlib.sha256(source.read_bytes()).hexdigest(),
                      "normal_driving": False, "truth": truth})
    data = {"manifest_version": 1, "seed": 2026,
            "source": {"id": "synthetic-replay", "version": "1", "label_schema": "openroadeye-v1"},
            "clips": clips}
    (HERE / "manifest.json").write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
