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
    assert report["counts"]["true_positive"] == 4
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
