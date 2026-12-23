use openroadeye_core::*;
use std::{fs, path::PathBuf};

const HEADER: &str = r#"{"contract_version":1}"#;

fn fixture(name: &str) -> String {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../fixtures/replay");
    fs::read_to_string(dir.join(format!("{name}.jsonl"))).unwrap()
}

/// Pads a valid record with trailing ASCII whitespace (valid JSON) to exactly
/// `len` bytes, so only the byte cap can decide acceptance.
fn padded(record: &str, len: usize) -> String {
    assert!(record.len() <= len);
    format!("{record}{}", " ".repeat(len - record.len()))
}

const EMPTY_FRAME: &str = r#"{"frame_seq":0,"capture_ns":0,"vehicles":[],"lanes":[]}"#;

#[test]
fn start_rejects_bad_headers() {
    assert_eq!(
        Session::start(r#"{"contract_version":2}"#).unwrap_err(),
        FeedError::UnsupportedVersion
    );
    for bad in [
        "",
        "not json",
        r#"{"contract_version":1,"device":"x"}"#,
        r#"{"contract_version":-1}"#,
        r#"{"frame_seq":0}"#,
    ] {
        assert_eq!(
            Session::start(bad).unwrap_err(),
            FeedError::InvalidObservation,
            "{bad}"
        );
    }
    let at_cap = padded(HEADER, MAX_LINE_BYTES);
    assert_eq!(at_cap.len(), MAX_LINE_BYTES);
    Session::start(&at_cap).unwrap();
    let over = padded(HEADER, MAX_LINE_BYTES + 1);
    assert_eq!(
        Session::start(&over).unwrap_err(),
        FeedError::InvalidObservation
    );
}

#[test]
fn rejected_lines_do_not_change_state_and_retry_matches_clean_replay() {
    let text = fixture("solid_crossing");
    let clean = replay(&text).unwrap();
    assert_eq!(clean.len(), 1);

    let mut lines = text.lines();
    let header = lines.next().unwrap();
    let mut session = Session::start(header).unwrap();
    let oversized = padded(EMPTY_FRAME, MAX_LINE_BYTES + 1);
    let mut events = Vec::new();
    for (i, line) in lines.enumerate() {
        // Rejections before each real frame must not consume its sequence slot.
        let seq = i as u64;
        let ns = seq * 100_000_000;
        let nan_bbox = format!(
            r#"{{"frame_seq":{seq},"capture_ns":{ns},"vehicles":[{{"bbox":[0.5,0.5,0.4,0.8],"confidence":0.9}}],"lanes":[]}}"#
        );
        let negative_ns =
            format!(r#"{{"frame_seq":{seq},"capture_ns":-1,"vehicles":[],"lanes":[]}}"#);
        for bad in [
            "",
            "{",
            "[]",
            nan_bbox.as_str(),
            negative_ns.as_str(),
            oversized.as_str(),
            r#"{"frame_seq":0,"capture_ns":0,"vehicles":[],"lanes":[],"plate":"x"}"#,
        ] {
            assert_eq!(
                session.feed_line(bad),
                Err(FeedError::InvalidObservation),
                "{bad:.60}"
            );
        }
        events.extend(session.feed_line(line).unwrap());
    }
    assert_eq!(events, clean);
}

#[test]
fn stale_line_is_rejected_and_next_valid_frame_still_accepted() {
    let mut session = Session::start(HEADER).unwrap();
    let f = |seq: u64, ns: u64| {
        format!(r#"{{"frame_seq":{seq},"capture_ns":{ns},"vehicles":[],"lanes":[]}}"#)
    };
    session.feed_line(&f(5, 500)).unwrap();
    assert_eq!(session.feed_line(&f(5, 600)), Err(FeedError::StaleFrame));
    assert_eq!(session.feed_line(&f(6, 500)), Err(FeedError::StaleFrame));
    assert_eq!(session.feed_line(&f(4, 400)), Err(FeedError::StaleFrame));
    session.feed_line(&f(6, 600)).unwrap();
}

#[test]
fn stop_is_idempotent_and_closes_both_feed_paths() {
    let mut session = Session::start(HEADER).unwrap();
    assert!(!session.is_closed());
    session.stop();
    session.stop();
    assert!(session.is_closed());
    let line = r#"{"frame_seq":0,"capture_ns":0,"vehicles":[],"lanes":[]}"#;
    assert_eq!(session.feed_line(line), Err(FeedError::ClosedSession));
    assert_eq!(session.feed_line("garbage"), Err(FeedError::ClosedSession));
    let frame: Frame = serde_json::from_str(line).unwrap();
    assert_eq!(session.feed(&frame), Err(FeedError::ClosedSession));
    assert_eq!(FeedError::ClosedSession.to_string(), "closed_session");
}

#[test]
fn new_session_has_no_history_from_a_stopped_one() {
    let text = fixture("solid_crossing");
    let mut lines = text.lines();
    let header = lines.next().unwrap();
    let mut first = Session::start(header).unwrap();
    for line in lines.by_ref().take(4) {
        first.feed_line(line).unwrap();
    }
    first.stop();
    // Sequence numbers restart in a new session; no cross-session identity.
    let mut second = Session::start(header).unwrap();
    let mut events = Vec::new();
    for line in text.lines().skip(1) {
        events.extend(second.feed_line(line).unwrap());
    }
    assert_eq!(events, replay(&text).unwrap());
}

#[test]
fn frame_line_accepted_at_cap_and_rejected_one_byte_over() {
    let mut session = Session::start(HEADER).unwrap();
    let over = padded(EMPTY_FRAME, MAX_LINE_BYTES + 1);
    assert_eq!(session.feed_line(&over), Err(FeedError::InvalidObservation));
    // The rejected oversized frame did not consume its sequence slot.
    let at_cap = padded(EMPTY_FRAME, MAX_LINE_BYTES);
    assert_eq!(at_cap.len(), MAX_LINE_BYTES);
    session.feed_line(&at_cap).unwrap();
}

#[test]
fn stale_frames_leave_populated_crossing_session_unchanged() {
    let text = fixture("solid_crossing");
    let clean = replay(&text).unwrap();
    assert_eq!(clean.len(), 1);
    let mut lines = text.lines();
    let mut session = Session::start(lines.next().unwrap()).unwrap();
    let mut events = Vec::new();
    let mut prev: Option<Frame> = None;
    for line in lines {
        let frame: Frame = serde_json::from_str(line).unwrap();
        if let Some(p) = &prev {
            // Populated frames (vehicles and lanes) that are stale by seq, by
            // capture time, or both; none may touch tracks or sequence state.
            let mut same_seq = frame.clone();
            same_seq.frame_seq = p.frame_seq;
            let mut old_ns = frame.clone();
            old_ns.capture_ns = p.capture_ns;
            let mut older = frame.clone();
            older.frame_seq = p.frame_seq.saturating_sub(1);
            older.capture_ns = p.capture_ns.saturating_sub(1);
            for stale in [&same_seq, &old_ns, &older, p] {
                assert!(!stale.vehicles.is_empty() && !stale.lanes.is_empty());
                assert_eq!(session.feed(stale), Err(FeedError::StaleFrame));
            }
        }
        events.extend(session.feed(&frame).unwrap());
        prev = Some(frame);
    }
    assert_eq!(events, clean);
}

#[test]
fn replay_enforces_line_cap_on_header_and_frames() {
    let frame_at_cap = padded(EMPTY_FRAME, MAX_LINE_BYTES);
    let frame_over = padded(EMPTY_FRAME, MAX_LINE_BYTES + 1);
    let ok = format!("{HEADER}\n{frame_at_cap}\n");
    assert_eq!(replay(&ok), Ok(vec![]));
    let big_frame = format!("{HEADER}\n{frame_over}\n");
    assert_eq!(replay(&big_frame), Err(FeedError::InvalidObservation));
    let header_at_cap = format!("{}\n", padded(HEADER, MAX_LINE_BYTES));
    assert_eq!(replay(&header_at_cap), Ok(vec![]));
    let header_over = format!("{}\n", padded(HEADER, MAX_LINE_BYTES + 1));
    assert_eq!(replay(&header_over), Err(FeedError::InvalidObservation));
}

#[test]
fn replay_rejects_misplaced_header() {
    let two = format!("{HEADER}\n{HEADER}\n");
    assert_eq!(replay(&two), Err(FeedError::InvalidObservation));
}

const GEOMETRY: &str = r#"{"width":1920,"height":1080,"rotation_deg":0,"mirrored":false}"#;

fn frame_with(seq: u64, capture: &str) -> String {
    format!(
        r#"{{"frame_seq":{seq},"capture_ns":{seq},"vehicles":[],"lanes":[],"capture":{capture}}}"#
    )
}

#[test]
fn header_metadata_is_optional_and_validated() {
    Session::start(&format!(
        r#"{{"contract_version":1,"session_id":"a1-b2","capture":{GEOMETRY}}}"#
    ))
    .unwrap();
    for bad in [
        r#"{"contract_version":1,"session_id":""}"#.to_string(),
        r#"{"contract_version":1,"session_id":"has space"}"#.to_string(),
        format!(
            r#"{{"contract_version":1,"session_id":"{}"}}"#,
            "a".repeat(65)
        ),
        format!(
            r#"{{"contract_version":1,"capture":{}}}"#,
            GEOMETRY.replace("false", "true")
        ),
        format!(
            r#"{{"contract_version":1,"capture":{}}}"#,
            GEOMETRY.replace(":0,", ":45,")
        ),
    ] {
        assert_eq!(
            Session::start(&bad).unwrap_err(),
            FeedError::InvalidObservation,
            "{bad}"
        );
    }
}

#[test]
fn incompatible_geometry_is_rejected_and_counted() {
    let header = format!(r#"{{"contract_version":1,"capture":{GEOMETRY}}}"#);
    let mut session = Session::start(&header).unwrap();
    session.feed_line(&frame_with(1, GEOMETRY)).unwrap();
    let rotated = GEOMETRY.replace(":0,", ":90,");
    assert_eq!(
        session.feed_line(&frame_with(2, &rotated)),
        Err(FeedError::InvalidObservation)
    );
    session.feed_line(&frame_with(2, GEOMETRY)).unwrap();
    assert_eq!(
        session.feed_line(&frame_with(2, GEOMETRY)),
        Err(FeedError::StaleFrame)
    );
    assert_eq!(session.feed_line("{"), Err(FeedError::InvalidObservation));
    session.stop();
    session.stop();
    assert_eq!(
        session.stats(),
        Stats {
            accepted_frames: 2,
            rejected_invalid: 2,
            rejected_stale: 1,
            events: 0,
            frames_without_motion: 2,
            frames_without_solid_line: 2,
        }
    );
    // A new session starts clean.
    assert_eq!(Session::start(HEADER).unwrap().stats(), Stats::default());
}

#[test]
fn session_id_is_exposed_and_stats_survive_stop() {
    let mut s = Session::start(r#"{"contract_version":1,"session_id":"abc-123"}"#).unwrap();
    assert_eq!(s.session_id(), Some("abc-123"));
    s.feed_line(r#"{"frame_seq":0,"capture_ns":0,"vehicles":[],"lanes":[]}"#)
        .unwrap();
    assert!(s.feed_line("{").is_err());
    s.stop();
    assert_eq!(s.stats().accepted_frames, 1);
    assert_eq!(s.stats().rejected_invalid, 1);
    assert_eq!(s.stats().frames_without_solid_line, 1);
    assert_eq!(Session::start(HEADER).unwrap().session_id(), None);
}
