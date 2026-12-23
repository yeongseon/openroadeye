use openroadeye_core::*;
use std::{collections::BTreeMap, fs, path::PathBuf};

fn fixtures() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../fixtures/replay")
}

#[test]
fn synthetic_fixtures_match_expected_directions() {
    let expected: BTreeMap<String, Vec<Direction>> =
        serde_json::from_str(&fs::read_to_string(fixtures().join("expected.json")).unwrap())
            .unwrap();
    assert!(!expected.is_empty());
    for (name, directions) in expected {
        let text = fs::read_to_string(fixtures().join(format!("{name}.jsonl"))).unwrap();
        let events = replay(&text).unwrap();
        let actual: Vec<Direction> = events.iter().map(|e| e.direction).collect();
        assert_eq!(actual, directions, "{name}");
        assert_eq!(
            replay(&text).unwrap(),
            events,
            "{name} is not deterministic"
        );
    }
}

fn frame(seq: u64, ns: u64) -> Frame {
    Frame {
        frame_seq: seq,
        capture_ns: ns,
        vehicles: vec![],
        lanes: vec![],
        motion: None,
        capture: None,
    }
}

#[test]
fn rejects_stale_and_invalid_input() {
    let mut engine = Engine::new(Config::default());
    engine.feed(&frame(1, 10)).unwrap();
    assert_eq!(engine.feed(&frame(1, 20)), Err(FeedError::StaleFrame));
    assert_eq!(engine.feed(&frame(2, 10)), Err(FeedError::StaleFrame));

    for bbox in [
        [0.5, 0.5, 0.4, 0.8],
        [0.1, 0.1, f64::NAN, 0.2],
        [0.0, 0.0, 1.1, 1.0],
    ] {
        let mut bad = frame(3, 30);
        bad.vehicles.push(Vehicle {
            bbox,
            confidence: 0.9,
        });
        assert_eq!(engine.feed(&bad), Err(FeedError::InvalidObservation));
    }
    let mut bad = frame(3, 30);
    bad.lanes.push(Lane {
        points: vec![[0.5, 0.9], [0.5, 0.4]],
        kind: LaneKind::Solid,
        confidence: 0.9,
    });
    assert_eq!(engine.feed(&bad), Err(FeedError::InvalidObservation));
    // Rejected frames did not advance the session.
    engine.feed(&frame(2, 20)).unwrap();
}

#[test]
fn rejects_unsupported_or_malformed_replay() {
    assert_eq!(
        replay("{\"contract_version\":2}\n"),
        Err(FeedError::UnsupportedVersion)
    );
    assert_eq!(replay(""), Err(FeedError::InvalidObservation));
    assert_eq!(
        replay("{\"contract_version\":1}\n{\"plate\":\"x\"}\n"),
        Err(FeedError::InvalidObservation)
    );
}
