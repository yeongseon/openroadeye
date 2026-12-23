//! OpenRoadEye perception event core: no camera frames, files, clock or network.

mod engine;
mod session;
mod types;

pub use engine::{Config, Engine};
pub use session::{Session, Stats};
pub use types::*;

/// Replays a JSON Lines fixture (header, then one frame per line) with default
/// thresholds. Any malformed, oversized or rejected line fails the whole replay.
pub fn replay(jsonl: &str) -> Result<Vec<Event>, FeedError> {
    let mut lines = jsonl.lines().filter(|l| !l.trim().is_empty());
    let mut session = Session::start(lines.next().ok_or(FeedError::InvalidObservation)?)?;
    let mut events = Vec::new();
    for line in lines {
        events.extend(session.feed_line(line)?);
    }
    session.stop();
    Ok(events)
}
