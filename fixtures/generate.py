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


def double(xs, gap, left="solid", right="solid"):
    """Two parallel markings centred on 0.5."""
    result = frames(xs)
    for frame in result:
        frame["lanes"] = [lane(round(0.5 - gap / 2, 3), left), lane(round(0.5 + gap / 2, 3), right)]
    return result


WIDE_CROSS = [0.34, 0.34, 0.34, 0.40, 0.46, 0.52, 0.58, 0.64, 0.68, 0.68, 0.68]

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
    "double_solid_narrow": (double(WIDE_CROSS, 0.02), ["left_to_right"]),
    "double_solid_wide": (double(WIDE_CROSS, 0.05), ["left_to_right"]),
    # Only the marking on the side the vehicle comes from decides.
    "solid_then_dashed": (double(WIDE_CROSS, 0.04, right="dashed"), ["left_to_right"]),
    "dashed_then_solid": (double(WIDE_CROSS, 0.04, left="dashed"), []),
    # One vehicle leaves and another, stationary, appears across the line.
    "vehicle_handoff": (frames([0.42] * 4 + [0.55] * 4), []),
    "vehicle_handoff_after_hole": (frames([0.42] * 4 + [None] * 5 + [0.55] * 4), []),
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
