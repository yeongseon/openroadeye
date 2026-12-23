import json
from pathlib import Path

import openroadeye
import pytest

FIXTURES = Path(__file__).parents[3] / "fixtures" / "replay"
EXPECTED = json.loads((FIXTURES / "expected.json").read_text())


@pytest.mark.parametrize("name", sorted(EXPECTED))
def test_fixture_matches_rust_expectation(name):
    events = json.loads(openroadeye.replay_json((FIXTURES / f"{name}.jsonl").read_text()))
    assert [e["direction"] for e in events] == EXPECTED[name]


def test_unsupported_version():
    with pytest.raises(ValueError, match="unsupported_version"):
        openroadeye.replay_json('{"contract_version":2}\n')


HEADER = '{"contract_version":1}'
EMPTY = '{{"frame_seq":{seq},"capture_ns":{ns},"vehicles":[],"lanes":[]}}'


def test_session_matches_replay_and_retries_after_rejection():
    text = (FIXTURES / "solid_crossing.jsonl").read_text()
    header, *frames = text.splitlines()
    session = openroadeye.Session(header)
    events = []
    for line in frames:
        for bad in ["", "{", '{"plate":"x"}']:
            with pytest.raises(ValueError, match="invalid_observation"):
                session.feed_json(bad)
        events += json.loads(session.feed_json(line))
    assert events == json.loads(openroadeye.replay_json(text))


def test_session_stale_then_closed():
    session = openroadeye.Session(HEADER)
    session.feed_json(EMPTY.format(seq=1, ns=10))
    with pytest.raises(ValueError, match="stale_frame"):
        session.feed_json(EMPTY.format(seq=1, ns=20))
    session.feed_json(EMPTY.format(seq=2, ns=20))
    assert not session.closed
    session.stop()
    session.stop()
    assert session.closed
    with pytest.raises(ValueError, match="closed_session"):
        session.feed_json(EMPTY.format(seq=3, ns=30))


MAX_LINE_BYTES = 128 * 1024  # mirrors openroadeye_core::MAX_LINE_BYTES


def padded(record, size):
    # Trailing ASCII whitespace keeps the record schema-valid JSON.
    assert len(record) <= size
    return record.ljust(size)


def test_session_rejects_bad_header():
    with pytest.raises(ValueError, match="unsupported_version"):
        openroadeye.Session('{"contract_version":2}')
    with pytest.raises(ValueError, match="invalid_observation"):
        openroadeye.Session("")


def test_line_cap_is_exact_for_header_frame_and_replay():
    frame = EMPTY.format(seq=1, ns=1)
    openroadeye.Session(padded(HEADER, MAX_LINE_BYTES))
    with pytest.raises(ValueError, match="invalid_observation"):
        openroadeye.Session(padded(HEADER, MAX_LINE_BYTES + 1))

    session = openroadeye.Session(HEADER)
    with pytest.raises(ValueError, match="invalid_observation"):
        session.feed_json(padded(frame, MAX_LINE_BYTES + 1))
    # The rejected frame did not consume seq 1.
    assert json.loads(session.feed_json(padded(frame, MAX_LINE_BYTES))) == []

    at_cap = f"{HEADER}\n{padded(frame, MAX_LINE_BYTES)}\n"
    assert json.loads(openroadeye.replay_json(at_cap)) == []
    over = f"{HEADER}\n{padded(frame, MAX_LINE_BYTES + 1)}\n"
    with pytest.raises(ValueError, match="invalid_observation"):
        openroadeye.replay_json(over)
    with pytest.raises(ValueError, match="invalid_observation"):
        openroadeye.replay_json(padded(HEADER, MAX_LINE_BYTES + 1) + "\n")


def test_session_stats_are_aggregate_counts():
    session = openroadeye.Session('{"contract_version":1}')
    session.feed_json('{"frame_seq":0,"capture_ns":0,"vehicles":[],"lanes":[]}')
    with pytest.raises(ValueError):
        session.feed_json("{")
    stats = json.loads(session.stats_json())
    assert stats["accepted_frames"] == 1 and stats["rejected_invalid"] == 1


def test_session_id_and_stats_after_stop():
    session = openroadeye.Session('{"contract_version":1,"session_id":"abc-123"}')
    assert session.session_id == "abc-123"
    session.feed_json(EMPTY.format(seq=1, ns=1))
    with pytest.raises(ValueError, match="stale_frame"):
        session.feed_json(EMPTY.format(seq=1, ns=2))
    session.stop()
    stats = json.loads(session.stats_json())
    assert stats["accepted_frames"] == 1 and stats["rejected_stale"] == 1
    assert openroadeye.Session(HEADER).session_id is None
