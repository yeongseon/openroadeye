//! Session lifecycle around the engine: version handshake, bounded parsing and
//! an idempotent stop. A session is single-owner; callers needing sharing must
//! serialise access themselves.

use crate::engine::{Config, Engine};
use crate::types::*;

#[derive(Debug)]
pub struct Session {
    engine: Engine,
    closed: bool,
}

fn check_len(line: &str) -> Result<(), FeedError> {
    if line.len() > MAX_LINE_BYTES {
        Err(FeedError::InvalidObservation)
    } else {
        Ok(())
    }
}

impl Session {
    /// Opens a session with default thresholds from a header record
    /// (`{"contract_version":1}`). Nothing is created on failure.
    pub fn start(header_line: &str) -> Result<Self, FeedError> {
        Self::start_with(header_line, Config::default())
    }

    pub fn start_with(header_line: &str, config: Config) -> Result<Self, FeedError> {
        check_len(header_line)?;
        let header: Header =
            serde_json::from_str(header_line).map_err(|_| FeedError::InvalidObservation)?;
        if header.contract_version != CONTRACT_VERSION {
            return Err(FeedError::UnsupportedVersion);
        }
        Ok(Self {
            engine: Engine::new(config),
            closed: false,
        })
    }

    pub fn is_closed(&self) -> bool {
        self.closed
    }

    /// Feeds one parsed frame. A rejected frame leaves the session unchanged,
    /// so the caller may retry with a corrected frame.
    pub fn feed(&mut self, frame: &Frame) -> Result<Vec<Event>, FeedError> {
        if self.closed {
            return Err(FeedError::ClosedSession);
        }
        self.engine.feed(frame)
    }

    /// Parses one bounded JSON frame record and feeds it. Oversized or malformed
    /// text is rejected before any state changes.
    pub fn feed_line(&mut self, line: &str) -> Result<Vec<Event>, FeedError> {
        if self.closed {
            return Err(FeedError::ClosedSession);
        }
        check_len(line)?;
        let frame: Frame = serde_json::from_str(line).map_err(|_| FeedError::InvalidObservation)?;
        self.engine.feed(&frame)
    }

    /// Idempotent. Drops all track, line and side history.
    pub fn stop(&mut self) {
        self.closed = true;
        self.engine = Engine::default();
    }
}
