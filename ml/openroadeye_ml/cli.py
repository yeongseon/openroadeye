"""Offline evaluation through the shared Rust core. Prints aggregate JSON only."""

import argparse
import json
import sys
from collections import Counter

import openroadeye

from . import manifest, metrics

TOLERANCE_NS = 500_000_000


def _duration_ns(text):
    stamps = [json.loads(line)["capture_ns"] for line in text.splitlines()[1:] if line.strip()]
    return stamps[-1] - stamps[0] if stamps else 0


def evaluate(clips, tolerance_ns=TOLERANCE_NS):
    totals = Counter(true_positive=0, missed=0, false_positive=0, duplicate=0,
                     wrong_direction=0, ignored_uncertain=0)
    normal_false, normal_ns = 0, 0
    for clip in clips:
        events = json.loads(openroadeye.replay_json(clip["text"]))
        counts = metrics.match_clip(events, clip["truth"], tolerance_ns)
        totals.update(counts)
        if clip["normal_driving"]:
            normal_false += counts["false_positive"]
            normal_ns += _duration_ns(clip["text"])
    true_positive = totals["true_positive"]
    hours = normal_ns / 3.6e12
    return {
        "clips": len(clips),
        "groups": len({c["group"] for c in clips}),
        "counts": dict(totals),
        "precision": metrics.ratio(true_positive, true_positive + totals["false_positive"]),
        "recall": metrics.ratio(true_positive, true_positive + totals["missed"]),
        "normal_driving": {"hours": hours, "false_alarms": normal_false,
                           "false_alarms_per_hour": normal_false / hours if hours else None},
        "not_measured": ["vehicle association accuracy (needs box-level labels)"],
    }


def main(argv=None):
    parser = argparse.ArgumentParser(prog="openroadeye-eval", description=__doc__)
    parser.add_argument("manifest")
    parser.add_argument("--split", choices=(*manifest.SPLITS, "all"), default="test")
    parser.add_argument("--tolerance-ms", type=int, default=TOLERANCE_NS // 1_000_000)
    parser.add_argument("--expect-holdout", help="fail if the test set digest differs")
    args = parser.parse_args(argv)
    try:
        data, clips = manifest.load(args.manifest)
        digest = manifest.holdout_digest(clips)
        if args.expect_holdout and args.expect_holdout != digest:
            raise manifest.ManifestError("holdout changed since it was recorded")
        chosen = [c for c in clips if args.split in ("all", c["split"])]
        if not chosen:
            raise manifest.ManifestError(f"no clips in split {args.split}")
        report = evaluate(chosen, args.tolerance_ms * 1_000_000)
    except (OSError, ValueError, KeyError) as error:
        print(f"error: {type(error).__name__}: {error}", file=sys.stderr)
        return 2
    report.update(split=args.split, source=data["source"], seed=data["seed"],
                  holdout_digest=digest, tolerance_ms=args.tolerance_ms)
    print(json.dumps(report, indent=2, sort_keys=True))
    return 0


if __name__ == "__main__":
    sys.exit(main())
