//! Session lifecycle around the engine: version handshake, bounded parsing and
//! an idempotent stop. A session is single-owner; callers needing sharing must
//! serialise access themselves.

use crate::engine::{Config, Engine};
use crate::types::*;
use serde::Serialize;

/// Aggregate counters for one session. No frames, coordinates or identifiers.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize)]
pub struct Stats {
    pub accepted_frames: u64,
    pub rejected_invalid: u64,
    pub rejected_stale: u64,
    pub events: u64,
    /// Accepted frames without any motion sample.
    pub frames_without_motion: u64,
    /// Accepted frames without a confident solid line: the state is unknown, not negative.
    pub frames_without_solid_line: u64,
}

#[derive(Debug)]
pub struct Session {
    engine: Engine,
    config: Config,
    capture: Option<CaptureGeometry>,
    session_id: Option<String>,
    stats: Stats,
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
        header.validate()?;
        Ok(Self {
            engine: Engine::new(config),
            config,
            capture: header.capture,
            session_id: header.session_id,
            stats: Stats::default(),
            closed: false,
        })
    }

    /// The caller-chosen ephemeral label from the header, if any.
    pub fn session_id(&self) -> Option<&str> {
        self.session_id.as_deref()
    }

    pub fn is_closed(&self) -> bool {
        self.closed
    }

    /// Counters survive `stop`; they reset only with a new session.
    pub fn stats(&self) -> Stats {
        self.stats
    }

    /// Feeds one parsed frame. A rejected frame leaves the tracking state
    /// unchanged (only the rejection counters move), so the caller may retry.
    /// Events are returned immediately: there is no queue and nothing to overflow.
    pub fn feed(&mut self, frame: &Frame) -> Result<Vec<Event>, FeedError> {
        if self.closed {
            return Err(FeedError::ClosedSession);
        }
        let result = if frame.capture.is_some() && frame.capture != self.capture {
            // A geometry change needs a new session.
            Err(FeedError::InvalidObservation)
        } else {
            self.engine.feed(frame)
        };
        match &result {
            Ok(events) => {
                self.stats.accepted_frames += 1;
                self.stats.events += events.len() as u64;
                if frame.motion.is_none() {
                    self.stats.frames_without_motion += 1;
                }
                let solid = frame.lanes.iter().any(|l| {
                    l.kind == LaneKind::Solid && l.confidence >= self.config.min_lane_confidence
                });
                if !solid {
                    self.stats.frames_without_solid_line += 1;
                }
            }
            Err(FeedError::StaleFrame) => self.stats.rejected_stale += 1,
            Err(_) => self.stats.rejected_invalid += 1,
        }
        result
    }

    /// Parses one bounded JSON frame record and feeds it. Oversized or malformed
    /// text is rejected before any tracking state changes.
    pub fn feed_line(&mut self, line: &str) -> Result<Vec<Event>, FeedError> {
        if self.closed {
            return Err(FeedError::ClosedSession);
        }
        let parsed = check_len(line).and_then(|()| {
            serde_json::from_str::<Frame>(line).map_err(|_| FeedError::InvalidObservation)
        });
        match parsed {
            Ok(frame) => self.feed(&frame),
            Err(error) => {
                self.stats.rejected_invalid += 1;
                Err(error)
            }
        }
    }

    /// Idempotent. Drops all track, line and side history.
    pub fn stop(&mut self) {
        self.closed = true;
        self.engine = Engine::default();
    }
}
