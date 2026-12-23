"""Dataset manifests and group-based splits. Paths stay relative and local."""

import hashlib
import json
from pathlib import Path, PurePosixPath, PureWindowsPath

SPLITS = ("train", "validation", "test")
LABELS = ("event", "uncertain")
DIRECTIONS = ("left_to_right", "right_to_left")


class ManifestError(ValueError):
    pass


def _require(condition, message):
    if not condition:
        raise ManifestError(message)


def _relative(path):
    posix, windows = PurePosixPath(path), PureWindowsPath(path)
    _require(not posix.is_absolute() and not windows.is_absolute() and not windows.drive
             and ".." not in posix.parts and ".." not in windows.parts,
             "replay paths must be relative and stay inside the manifest folder")
    return path


def split_of(group, seed, ratios=(0.6, 0.2, 0.2)):
    """Stable split for a trip/source group; adding groups never moves old ones."""
    digest = hashlib.sha256(f"{seed}:{group}".encode()).digest()
    point = int.from_bytes(digest[:8], "big") / 2**64
    if point < ratios[0]:
        return "train"
    return "validation" if point < ratios[0] + ratios[1] else "test"


def load(path):
    """Validates a manifest and its files. Returns clips with split and text."""
    path = Path(path)
    data = json.loads(path.read_text(encoding="utf-8"))
    _require(data.get("manifest_version") == 1, "unsupported manifest_version")
    source = data.get("source", {})
    _require(all(source.get(k) for k in ("id", "version", "label_schema")),
             "source needs id, version and label_schema")
    seed = data.get("seed")
    _require(isinstance(seed, int), "seed must be an integer")
    clips, ids, content = [], set(), {}
    for clip in data.get("clips", []):
        _require(clip["id"] not in ids, "duplicate clip id")
        ids.add(clip["id"])
        for item in clip["truth"]:
            _require(item["label"] in LABELS and item["direction"] in DIRECTIONS
                     and 0 <= item["start_ns"] <= item["end_ns"], "invalid truth entry")
        _require(not (clip["normal_driving"] and any(t["label"] == "event" for t in clip["truth"])),
                 "normal_driving clips cannot contain events")
        raw = (path.parent / _relative(clip["replay"])).read_bytes()
        _require(hashlib.sha256(raw).hexdigest() == clip["sha256"], "replay checksum mismatch")
        other = content.setdefault(clip["sha256"], clip["group"])
        _require(other == clip["group"], "identical replay appears in two groups")
        clips.append({**clip, "split": split_of(clip["group"], seed),
                      "text": raw.decode("utf-8")})
    _require(clips, "manifest has no clips")
    return data, clips


def holdout_digest(clips):
    """Changes whenever the test set or its labels change."""
    held = sorted((c["id"], c["sha256"], json.dumps(c["truth"], sort_keys=True))
                  for c in clips if c["split"] == "test")
    return hashlib.sha256(json.dumps(held).encode()).hexdigest()


def check_calibration(clips, calibration_ids):
    """Quantization calibration may only draw on training groups."""
    by_id = {c["id"]: c for c in clips}
    _require(all(i in by_id and by_id[i]["split"] == "train" for i in calibration_ids),
             "calibration clips must all belong to the training split")
