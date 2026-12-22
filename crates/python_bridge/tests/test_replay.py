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
