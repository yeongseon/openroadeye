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

/// Moves one vehicle across the markings returned for each frame index.
fn cross(reverse: bool, lanes: impl Fn(usize) -> Vec<(f64, LaneKind)>) -> Vec<Direction> {
    let mut xs = [
        0.34, 0.34, 0.34, 0.40, 0.46, 0.52, 0.58, 0.64, 0.68, 0.68, 0.68,
    ];
    if reverse {
        xs.reverse();
    }
    let mut engine = Engine::new(Config::default());
    let mut directions = Vec::new();
    for (i, x) in xs.into_iter().enumerate() {
        let mut f = frame(i as u64, i as u64 * 100_000_000);
        f.vehicles.push(Vehicle {
            bbox: [x - 0.1, 0.5, x + 0.1, 0.8],
            confidence: 0.9,
        });
        f.lanes = lanes(i)
            .into_iter()
            .map(|(x, kind)| Lane {
                points: vec![[x, 0.4], [x, 1.0]],
                kind,
                confidence: 0.9,
            })
            .collect();
        directions.extend(engine.feed(&f).unwrap().iter().map(|e| e.direction));
    }
    directions
}

#[test]
fn close_markings_are_one_boundary() {
    use Direction::*;
    use LaneKind::*;
    // Detector order does not matter, and the near marking decides per direction.
    for swap in [false, true] {
        let mixed = |_| {
            let mut l = vec![(0.48, Solid), (0.52, Dashed)];
            if swap {
                l.reverse();
            }
            l
        };
        assert_eq!(cross(false, mixed), [LeftToRight]);
        assert_eq!(cross(true, mixed), []);
    }
    assert_eq!(
        cross(true, |_| vec![(0.48, Solid), (0.52, Solid)]),
        [RightToLeft]
    );
    // A double line intermittently detected as either single marking.
    let flicker = |i: usize| match i % 3 {
        0 => vec![(0.48, Solid), (0.52, Solid)],
        1 => vec![(0.48, Solid)],
        _ => vec![(0.52, Solid)],
    };
    assert_eq!(cross(false, flicker), [LeftToRight]);
    assert_eq!(cross(true, flicker), [RightToLeft]);
}
