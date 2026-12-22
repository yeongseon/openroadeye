//! OpenRoadEye perception event core: no camera frames, files, clock or network.

mod engine;
mod types;

pub use engine::{Config, Engine};
pub use types::*;

/// Replays a JSON Lines fixture (header, then one frame per line) with default
/// thresholds. Any malformed or rejected line fails the whole replay.
pub fn replay(jsonl: &str) -> Result<Vec<Event>, FeedError> {
    let mut lines = jsonl.lines().filter(|l| !l.trim().is_empty());
    let header: Header = lines
        .next()
        .and_then(|l| serde_json::from_str(l).ok())
        .ok_or(FeedError::InvalidObservation)?;
    if header.contract_version != CONTRACT_VERSION {
        return Err(FeedError::UnsupportedVersion);
    }
    let mut engine = Engine::new(Config::default());
    let mut events = Vec::new();
    for line in lines {
        let frame: Frame = serde_json::from_str(line).map_err(|_| FeedError::InvalidObservation)?;
        events.extend(engine.feed(&frame)?);
    }
    Ok(events)
}
