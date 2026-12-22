//! Contract v1. Coordinates are normalized, oriented and unmirrored: x and y in
//! [0, 1], origin top-left. Timestamps are monotonic nanoseconds from session start.

use serde::{Deserialize, Serialize};

pub const CONTRACT_VERSION: u32 = 1;
pub const MAX_VEHICLES: usize = 64;
pub const MAX_LANES: usize = 16;
pub const MAX_LANE_POINTS: usize = 64;
/// Upper bound for one JSON Lines record; larger input is rejected before parsing.
pub const MAX_LINE_BYTES: usize = 128 * 1024;

#[derive(Debug, Clone, Copy, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Header {
    pub contract_version: u32,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Vehicle {
    /// `[left, top, right, bottom]`
    pub bbox: [f64; 4],
    pub confidence: f64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Deserialize, Serialize)]
#[serde(rename_all = "snake_case")]
pub enum LaneKind {
    Solid,
    Dashed,
    Unknown,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Lane {
    /// `[x, y]` points with strictly increasing y.
    pub points: Vec<[f64; 2]>,
    pub kind: LaneKind,
    pub confidence: f64,
}

#[derive(Debug, Clone, Copy, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Motion {
    pub yaw_rate_rad_s: f64,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Frame {
    pub frame_seq: u64,
    pub capture_ns: u64,
    pub vehicles: Vec<Vehicle>,
    pub lanes: Vec<Lane>,
    #[serde(default)]
    pub motion: Option<Motion>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Deserialize, Serialize)]
#[serde(rename_all = "snake_case")]
pub enum Direction {
    LeftToRight,
    RightToLeft,
}

/// A visual candidate, never a legal determination.
#[derive(Debug, Clone, PartialEq, Eq, Deserialize, Serialize)]
pub struct Event {
    pub event_id: u64,
    pub track_id: u64,
    pub start_ns: u64,
    pub end_ns: u64,
    pub direction: Direction,
    /// False when no motion sample accompanied the confirming frame.
    pub motion_checked: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FeedError {
    UnsupportedVersion,
    InvalidObservation,
    StaleFrame,
    /// The session was stopped; no further frames are accepted.
    ClosedSession,
}

impl std::fmt::Display for FeedError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(match self {
            Self::UnsupportedVersion => "unsupported_version",
            Self::InvalidObservation => "invalid_observation",
            Self::StaleFrame => "stale_frame",
            Self::ClosedSession => "closed_session",
        })
    }
}

impl std::error::Error for FeedError {}

fn unit(v: f64) -> bool {
    v.is_finite() && (0.0..=1.0).contains(&v)
}

impl Frame {
    pub(crate) fn validate(&self) -> Result<(), FeedError> {
        let vehicles_ok = self.vehicles.len() <= MAX_VEHICLES
            && self.vehicles.iter().all(|v| {
                let [l, t, r, b] = v.bbox;
                v.bbox.iter().all(|&c| unit(c)) && l < r && t < b && unit(v.confidence)
            });
        let lanes_ok = self.lanes.len() <= MAX_LANES
            && self.lanes.iter().all(|lane| {
                (2..=MAX_LANE_POINTS).contains(&lane.points.len())
                    && lane.points.iter().all(|p| unit(p[0]) && unit(p[1]))
                    && lane.points.windows(2).all(|w| w[0][1] < w[1][1])
                    && unit(lane.confidence)
            });
        let motion_ok = self.motion.is_none_or(|m| m.yaw_rate_rad_s.is_finite());
        if vehicles_ok && lanes_ok && motion_ok {
            Ok(())
        } else {
            Err(FeedError::InvalidObservation)
        }
    }
}
