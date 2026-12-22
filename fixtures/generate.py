"""Writes deterministic synthetic replay fixtures. Standard library only."""

import json
from pathlib import Path

OUT = Path(__file__).parent / "replay"
STEP_NS = 100_000_000


def lane(x, kind="solid"):
    return {"points": [[x, 0.4], [x, 1.0]], "kind": kind, "confidence": 0.9}


def car(cx):
    return {"bbox": [round(cx - 0.1, 3), 0.5, round(cx + 0.1, 3), 0.8], "confidence": 0.9}


CROSS = [0.38, 0.38, 0.38, 0.44, 0.50, 0.56, 0.62, 0.62, 0.62]


def frames(xs, kind="solid", lane_x=None, **extra):
    lane_x = lane_x or [0.5] * len(xs)
    return [
        {"frame_seq": i, "capture_ns": i * STEP_NS,
         "vehicles": [] if x is None else [car(x)], "lanes": [lane(lx, kind)], **extra}
        for i, (x, lx) in enumerate(zip(xs, lane_x))
    ]


def swap():
    """Two overlapping boxes around the line: identity is ambiguous."""
    result = frames([0.44] * 9)
    for i, frame in enumerate(result):
        if i >= 3:
            frame["vehicles"] = [car(0.44), car(0.56)] if i < 6 else [car(0.56)]
    return result


def long_gap():
    result = frames([0.38] * 3 + [0.62] * 3)
    for frame in result[3:]:
        frame["capture_ns"] += 2_000_000_000
    return result


def dropped_frames():
    result = frames(CROSS)
    for frame in result:
        frame["capture_ns"] *= 3
    return result


# name -> (frames, expected directions)
CASES = {
    "solid_crossing": (frames(CROSS), ["left_to_right"]),
    "solid_crossing_reverse": (frames(CROSS[::-1]), ["right_to_left"]),
    "dashed_line": (frames(CROSS, kind="dashed"), []),
    "unknown_line": (frames(CROSS, kind="unknown"), []),
    "camera_pan": (frames([0.38 + 0.03 * i for i in range(9)],
                          lane_x=[0.50 + 0.03 * i for i in range(9)]), []),
    "own_turn": (frames(CROSS, motion={"yaw_rate_rad_s": 0.4}), []),
    "jitter": (frames([0.49, 0.51] * 5), []),
    "single_outlier": (frames([0.38] * 4 + [0.62] + [0.38] * 4), []),
    "short_occlusion": (frames([0.38] * 3 + [None] * 2 + [0.38] * 3), []),
    "long_gap": (long_gap(), []),
    "ambiguous_tracks": (swap(), []),
    "dropped_frames": (dropped_frames(), ["left_to_right"]),
    "duplicate": (frames(CROSS + CROSS[::-1][1:]), ["left_to_right"]),
}


def main():
    OUT.mkdir(exist_ok=True)
    for name, (body, expected) in CASES.items():
        lines = [{"contract_version": 1}, *body]
        (OUT / f"{name}.jsonl").write_text(
            "".join(json.dumps(x, separators=(",", ":")) + "\n" for x in lines))
    expected = {name: directions for name, (_, directions) in CASES.items()}
    (OUT / "expected.json").write_text(json.dumps(expected, indent=2) + "\n")


if __name__ == "__main__":
    main()
