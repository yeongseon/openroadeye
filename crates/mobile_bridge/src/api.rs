//! Public bridge API (minimal prototype). Wire data is the same JSON Lines
//! contract v1 text the Rust and Python surfaces use; no frames or pixels cross
//! this boundary. No logic lives here: everything delegates to the core.

use flutter_rust_bridge::frb;
use openroadeye_core as core;

/// Contract error codes, identical to the core and Python surfaces. Thrown as
/// the Dart exception value. A Rust panic is caught by the generated glue and
/// surfaces as a Dart `PanicException`; it never unwinds across the FFI.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum BridgeError {
    UnsupportedVersion,
    InvalidObservation,
    StaleFrame,
    ClosedSession,
}

impl From<core::FeedError> for BridgeError {
    fn from(e: core::FeedError) -> Self {
        match e {
            core::FeedError::UnsupportedVersion => Self::UnsupportedVersion,
            core::FeedError::InvalidObservation => Self::InvalidObservation,
            core::FeedError::StaleFrame => Self::StaleFrame,
            core::FeedError::ClosedSession => Self::ClosedSession,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CrossingDirection {
    LeftToRight,
    RightToLeft,
}

/// A visual candidate, never a legal determination. Identifiers are
/// session-scoped and ephemeral.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RoadEvent {
    pub event_id: u64,
    pub track_id: u64,
    pub start_ns: u64,
    pub end_ns: u64,
    pub direction: CrossingDirection,
    /// Bounded evidence flag, not a probability: true only when a motion sample
    /// accompanied the confirming frame (the core's `motion_checked`).
    pub motion_checked: bool,
}

impl From<core::Event> for RoadEvent {
    fn from(e: core::Event) -> Self {
        Self {
            event_id: e.event_id,
            track_id: e.track_id,
            start_ns: e.start_ns,
            end_ns: e.end_ns,
            direction: match e.direction {
                core::Direction::LeftToRight => CrossingDirection::LeftToRight,
                core::Direction::RightToLeft => CrossingDirection::RightToLeft,
            },
            motion_checked: e.motion_checked,
        }
    }
}

/// Aggregate session counters (the core's `Stats`); no frames, coordinates or
/// identifiers. Counters survive `stop` and reset only with a new session.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct SessionStats {
    pub accepted_frames: u64,
    pub rejected_invalid: u64,
    pub rejected_stale: u64,
    pub events: u64,
    pub frames_without_motion: u64,
    /// Frames without a confident solid line: unknown, not negative.
    pub frames_without_solid_line: u64,
}

impl From<core::Stats> for SessionStats {
    fn from(s: core::Stats) -> Self {
        Self {
            accepted_frames: s.accepted_frames,
            rejected_invalid: s.rejected_invalid,
            rejected_stale: s.rejected_stale,
            events: s.events,
            frames_without_motion: s.frames_without_motion,
            frames_without_solid_line: s.frames_without_solid_line,
        }
    }
}

fn convert(events: Vec<core::Event>) -> Vec<RoadEvent> {
    events.into_iter().map(RoadEvent::from).collect()
}

#[frb(init)]
pub fn init_app() {
    flutter_rust_bridge::setup_default_user_utils();
}

/// Replays a whole JSON Lines fixture (header line, then frames).
pub fn replay(jsonl: String) -> Result<Vec<RoadEvent>, BridgeError> {
    Ok(convert(core::replay(&jsonl)?))
}

/// One engine session, single owner. Dart `dispose()` releases the Rust object;
/// call `stop()` first to drop tracking history deterministically.
#[frb(opaque)]
pub struct BridgeSession {
    inner: core::Session,
}

impl BridgeSession {
    /// Opens a session from the header record `{"contract_version":1}`.
    #[frb(sync)]
    pub fn new_session(header_json: String) -> Result<BridgeSession, BridgeError> {
        Ok(Self {
            inner: core::Session::start(&header_json)?,
        })
    }

    /// Feeds one frame record. Await each feed before feeding or stopping the same session.
    /// A rejected frame leaves the session unchanged.
    pub fn feed(&mut self, frame_json: String) -> Result<Vec<RoadEvent>, BridgeError> {
        Ok(convert(self.inner.feed_line(&frame_json)?))
    }

    /// Idempotent.
    pub fn stop(&mut self) {
        self.inner.stop();
    }

    #[frb(sync, getter)]
    pub fn stats(&self) -> SessionStats {
        self.inner.stats().into()
    }

    /// Header `session_id` (random, ephemeral), or null when absent.
    #[frb(sync, getter)]
    pub fn session_id(&self) -> Option<String> {
        self.inner.session_id().map(str::to_owned)
    }

    #[frb(sync, getter)]
    pub fn is_closed(&self) -> bool {
        self.inner.is_closed()
    }
}
