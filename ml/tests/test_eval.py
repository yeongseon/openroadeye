import json
import runpy
from pathlib import Path

import pytest

from openroadeye_ml import adapters, cli, manifest, metrics

ML = Path(__file__).parents[1]


def event(start, end, direction="left_to_right", label=None):
    item = {"start_ns": start, "end_ns": end, "direction": direction}
    return item if label is None else {**item, "label": label}


def test_match_counts_every_outcome_once():
    truth = [event(10, 20, label="event"), event(100, 110, label="event"),
             event(200, 210, label="uncertain"), event(300, 310, label="event")]
    predicted = [event(10, 20), event(11, 19), event(200, 210),
                 event(300, 310, "right_to_left"), event(500, 510)]
    assert metrics.match_clip(predicted, truth, 0) == {
        "true_positive": 1, "missed": 2, "false_positive": 3, "duplicate": 1,
        "wrong_direction": 1, "ignored_uncertain": 1}


def test_matching_is_maximal_not_first_come():
    truth = [event(0, 100, label="event"), event(0, 10, label="event")]
    predicted = [event(5, 6), event(50, 60)]
    assert metrics.match_clip(predicted, truth, 0)["true_positive"] == 2


def test_wilson_known_value():
    low, high = metrics.wilson(8, 10)
    assert (round(low, 3), round(high, 3)) == (0.490, 0.943)
    assert metrics.wilson(0, 0) is None


def test_ocr_report_has_no_strings():
    cases = [{"readable": True, "truth": "AAA", "read": "AAA"},
             {"readable": True, "truth": "BBB", "read": "BBX"},
             {"readable": False, "truth": None, "read": None},
             {"readable": False, "truth": None, "read": "CCC"}]
    report = metrics.ocr_report(cases)
    assert report["exact_on_readable"]["value"] == 0.5
    assert report["wrong_reads"] == 2 and report["rejected"] == 1
    assert not any(s in json.dumps(report) for s in ("AAA", "BBB", "CCC"))


def test_synthetic_manifest_end_to_end(capsys):
    runpy.run_path(str(ML / "synthetic" / "build_manifest.py"), run_name="__main__")
    assert cli.main([str(ML / "synthetic" / "manifest.json"), "--split", "all"]) == 0
    report = json.loads(capsys.readouterr().out)
    clips = json.loads((ML / "synthetic" / "manifest.json").read_text())["clips"]
    labelled = sum(len(c["truth"]) for c in clips)
    assert labelled >= 5
    assert report["counts"]["true_positive"] == labelled - 1
    # The engine suppresses the quick reverse crossing by design (dedup is per
    # vehicle and line), so the second truth event of "duplicate" is missed.
    assert report["counts"]["missed"] == 1
    assert report["counts"]["false_positive"] == 0
    digest = report["holdout_digest"]
    path = str(ML / "synthetic" / "manifest.json")
    assert cli.main([path, "--split", "all", "--expect-holdout", digest]) == 0
    assert cli.main([path, "--split", "all", "--expect-holdout", "0" * 64]) == 2


def test_splits_are_stable_and_group_disjoint():
    groups = [f"trip-{i}" for i in range(200)]
    first = {g: manifest.split_of(g, 1) for g in groups}
    assert first == {g: manifest.split_of(g, 1) for g in reversed(groups)}
    assert set(first.values()) == set(manifest.SPLITS)


def _write(tmp_path, clips):
    path = tmp_path / "manifest.json"
    path.write_text(json.dumps({
        "manifest_version": 1, "seed": 1,
        "source": {"id": "s", "version": "1", "label_schema": "x"}, "clips": clips}))
    return path


def _clip(tmp_path, name, group, replay="a.jsonl"):
    import hashlib
    (tmp_path / "a.jsonl").write_bytes(b'{"contract_version":1}\n')
    return {"id": name, "group": group, "replay": replay, "truth": [], "normal_driving": True,
            "sha256": hashlib.sha256((tmp_path / "a.jsonl").read_bytes()).hexdigest()}


def test_manifest_rejects_leakage_and_outside_paths(tmp_path):
    with pytest.raises(manifest.ManifestError, match="two groups"):
        manifest.load(_write(tmp_path, [_clip(tmp_path, "1", "a"), _clip(tmp_path, "2", "b")]))
    for bad in ("../a.jsonl", "/tmp/a.jsonl", "C:\\a.jsonl"):
        with pytest.raises(manifest.ManifestError, match="relative"):
            manifest.load(_write(tmp_path, [_clip(tmp_path, "1", "a", bad)]))
    _, clips = manifest.load(_write(tmp_path, [_clip(tmp_path, "1", "a")]))
    with pytest.raises(manifest.ManifestError, match="calibration"):
        manifest.check_calibration(clips, ["missing"])


def test_adapters_never_promote_unknown_labels():
    assert adapters.lane_kind({"line_type": "other"}) == "unknown"
    record = {"category": "other", "start_ns": 1, "end_ns": 2, "direction": "left_to_right"}
    assert adapters.event_truth(record)["label"] == "uncertain"
    with pytest.raises(adapters.SchemaError):
        adapters.event_truth({**record, "start_ns": 3})
    with pytest.raises(adapters.SchemaError):
        adapters.lane_kind({})


# ---- regressions: fixture goldens, identity confusion, quick returns, rates ----

import hashlib

import openroadeye

FIXTURES = ML.parent / "fixtures" / "replay"
STEP = 100_000_000
CROSS = [0.38] * 3 + [0.44, 0.50, 0.56, 0.62] + [0.62] * 2


def _replay(rows, step=STEP):
    """rows: per frame, a list of vehicle centre x. Synthetic, one solid line at 0.5."""
    lines = ['{"contract_version":1}']
    for i, xs in enumerate(rows):
        vehicles = [{"bbox": [round(x - 0.1, 3), 0.5, round(x + 0.1, 3), 0.8],
                     "confidence": 0.9} for x in xs]
        lines.append(json.dumps({
            "frame_seq": i, "capture_ns": i * step, "vehicles": vehicles,
            "lanes": [{"points": [[0.5, 0.4], [0.5, 1.0]], "kind": "solid", "confidence": 0.9}]},
            separators=(",", ":")))
    return "\n".join(lines) + "\n"


def _scored(name, text, truth=(), normal=False, group=None):
    return {"id": name, "group": group or name, "text": text, "normal_driving": normal,
            "truth": [dict(label="event", **t) for t in truth]}


def _directions(text):
    return [e["direction"] for e in json.loads(openroadeye.replay_json(text))]


def test_every_fixture_matches_golden_and_is_in_the_manifest():
    golden = json.loads((FIXTURES / "expected.json").read_text())
    names = {p.stem for p in FIXTURES.glob("*.jsonl")}
    assert names == set(golden)
    for name in names:
        assert _directions((FIXTURES / f"{name}.jsonl").read_text()) == golden[name], name
    runpy.run_path(str(ML / "synthetic" / "build_manifest.py"), run_name="__main__")
    listed = json.loads((ML / "synthetic" / "manifest.json").read_text())["clips"]
    assert {c["id"] for c in listed} == names
    for clip in listed:  # the local copy must be byte-identical to the shared fixture
        assert clip["sha256"] == hashlib.sha256(
            (FIXTURES / f"{clip['id']}.jsonl").read_bytes()).hexdigest()


def test_identity_confusion_yields_no_crossing():
    swap = _replay([[0.3, 0.7]] * 4 + [[0.7, 0.3]] * 4)              # two vehicles exchange sides
    passing = _replay([[a, b] for a, b in zip(CROSS, CROSS[::-1])])  # two vehicles cross paths
    for name, text in (("swap", swap), ("passing", passing)):
        assert _directions(text) == [], name
    report = cli.evaluate([_scored("swap", swap, normal=True),
                           _scored("pass", passing, normal=True)])
    assert report["counts"]["false_positive"] == 0
    assert report["normal_driving"]["false_alarms"] == 0


def test_quick_return_is_suppressed_but_a_later_return_is_reported():
    quick = _replay([[x] for x in CROSS + CROSS[::-1][1:]])
    later = _replay([[x] for x in CROSS + [0.62] * 20 + CROSS[::-1]])
    assert _directions(quick) == ["left_to_right"]
    assert _directions(later) == ["left_to_right", "right_to_left"]
    back = (len(CROSS) + 20) * STEP
    out = dict(direction="left_to_right", start_ns=3 * STEP, end_ns=6 * STEP)
    report = cli.evaluate([
        _scored("quick", quick, [out, dict(direction="right_to_left", start_ns=9 * STEP,
                                           end_ns=15 * STEP)]),
        _scored("later", later, [out, dict(direction="right_to_left", start_ns=back + 3 * STEP,
                                           end_ns=back + 6 * STEP)]),
    ], tolerance_ns=STEP)
    # Documented limitation, not hidden: the suppressed quick return counts as missed.
    assert report["counts"]["true_positive"] == 3 and report["counts"]["missed"] == 1
    assert report["counts"]["false_positive"] == 0 and report["counts"]["duplicate"] == 0


def test_false_alarms_per_hour_uses_only_normal_driving_time():
    crossing = _replay([[x] for x in CROSS])  # 0.8 s span, one crossing
    labelled = _scored("labelled", crossing, [dict(direction="left_to_right",
                                                   start_ns=3 * STEP, end_ns=6 * STEP)])
    normal = _scored("normal", crossing, normal=True)
    report = cli.evaluate([normal, labelled], tolerance_ns=STEP)
    hours = 0.8 / 3600
    assert report["normal_driving"]["false_alarms"] == 1
    assert report["normal_driving"]["hours"] == pytest.approx(hours)
    assert report["normal_driving"]["false_alarms_per_hour"] == pytest.approx(1 / hours)
    assert report["precision"]["count"] == 1 and report["precision"]["total"] == 2
    assert report["recall"]["value"] == 1.0
    assert cli.evaluate([labelled], tolerance_ns=STEP)["normal_driving"]["false_alarms_per_hour"] is None


def test_duplicate_wrong_direction_and_uncertain_scoring():
    truth = [event(10, 20, label="event"), event(100, 110, label="uncertain")]
    counts = metrics.match_clip(
        [event(10, 20), event(12, 18), event(100, 110, "right_to_left")], truth, 0)
    assert counts["duplicate"] == 1 and counts["false_positive"] == 1
    assert counts["ignored_uncertain"] == 1 and counts["missed"] == 0
    # An uncertain window overlapping a real event does not hide its duplicate.
    both = [event(10, 20, label="event"), event(10, 20, label="uncertain")]
    assert metrics.match_clip([event(10, 20), event(10, 20)], both, 0)["duplicate"] == 1
