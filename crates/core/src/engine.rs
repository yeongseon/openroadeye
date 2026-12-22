//! Conservative temporal crossing state machine. Ambiguity resets state instead
//! of producing an event. All thresholds are untuned engineering defaults.

use crate::types::*;
use std::collections::BTreeMap;

#[derive(Debug, Clone, Copy)]
pub struct Config {
    /// Horizontal distance from the line below which the side is undecided.
    pub hysteresis: f64,
    /// Consecutive observations needed to establish a side.
    pub stable_frames: u32,
    /// Longer gaps discard tracks, lines and side history.
    pub max_gap_ns: u64,
    pub min_vehicle_confidence: f64,
    pub min_lane_confidence: f64,
    /// Largest mean horizontal movement for a line to keep its identity.
    pub max_lane_shift: f64,
    pub min_iou: f64,
    /// Own turn rate above which all side history is discarded.
    pub max_yaw_rate_rad_s: f64,
    /// Minimum spacing of events for one vehicle and line.
    pub dedup_ns: u64,
}

impl Default for Config {
    fn default() -> Self {
        Self {
            hysteresis: 0.035,
            stable_frames: 3,
            max_gap_ns: 800_000_000,
            min_vehicle_confidence: 0.40,
            min_lane_confidence: 0.50,
            max_lane_shift: 0.045,
            min_iou: 0.20,
            max_yaw_rate_rad_s: 0.10,
            dedup_ns: 2_500_000_000,
        }
    }
}

#[derive(Debug, Clone)]
struct Track {
    id: u64,
    bbox: [f64; 4],
    seen_ns: u64,
}

#[derive(Debug, Clone)]
struct Line {
    id: u64,
    lane: Lane,
    seen_ns: u64,
}

#[derive(Debug, Clone, Copy, Default)]
struct Side {
    /// -1 left, 1 right, 0 not yet established.
    stable: i8,
    stable_ns: u64,
    run_side: i8,
    run: u32,
    last_event_ns: Option<u64>,
    seen_ns: u64,
}

#[derive(Debug, Default)]
pub struct Engine {
    config: Config,
    last: Option<(u64, u64)>,
    tracks: Vec<Track>,
    lines: Vec<Line>,
    sides: BTreeMap<(u64, u64), Side>,
    next_track: u64,
    next_line: u64,
    next_event: u64,
}

impl Engine {
    pub fn new(config: Config) -> Self {
        Self {
            config,
            ..Self::default()
        }
    }

    /// Consumes one frame. A rejected frame leaves the state untouched.
    pub fn feed(&mut self, frame: &Frame) -> Result<Vec<Event>, FeedError> {
        frame.validate()?;
        if let Some((seq, ns)) = self.last {
            if frame.frame_seq <= seq || frame.capture_ns <= ns {
                return Err(FeedError::StaleFrame);
            }
        }
        let now = frame.capture_ns;
        self.last = Some((frame.frame_seq, now));

        let gap = self.config.max_gap_ns;
        self.tracks.retain(|t| now - t.seen_ns <= gap);
        self.lines.retain(|l| now - l.seen_ns <= gap);
        self.sides.retain(|_, s| now - s.seen_ns <= gap);

        if frame
            .motion
            .is_some_and(|m| m.yaw_rate_rad_s.abs() > self.config.max_yaw_rate_rad_s)
        {
            self.sides.clear();
            return Ok(Vec::new());
        }

        let tracks = self.associate_vehicles(frame);
        let lines = self.associate_lines(frame);
        let mut events = Vec::new();
        for &(track_id, bbox) in &tracks {
            for (line_id, lane) in &lines {
                if lane.kind != LaneKind::Solid {
                    continue;
                }
                // Road contact proxy: bottom centre of the box, not tyre positions.
                let Some(line_x) = x_at(lane, bbox[3]) else {
                    continue;
                };
                let offset = (bbox[0] + bbox[2]) / 2.0 - line_x;
                let now_side: i8 = if offset > self.config.hysteresis {
                    1
                } else if offset < -self.config.hysteresis {
                    -1
                } else {
                    0
                };
                let state = self.sides.entry((track_id, *line_id)).or_default();
                state.seen_ns = now;
                if now_side == 0 {
                    state.run = 0;
                    continue;
                }
                state.run = if state.run_side == now_side {
                    state.run.saturating_add(1)
                } else {
                    1
                };
                state.run_side = now_side;
                if now_side == state.stable {
                    state.stable_ns = now;
                    continue;
                }
                if state.run < self.config.stable_frames {
                    continue;
                }
                let crossed = state.stable != 0;
                let start_ns = state.stable_ns;
                state.stable = now_side;
                state.stable_ns = now;
                let duplicate = state
                    .last_event_ns
                    .is_some_and(|t| now - t < self.config.dedup_ns);
                if crossed && !duplicate {
                    state.last_event_ns = Some(now);
                    self.next_event += 1;
                    events.push(Event {
                        event_id: self.next_event,
                        track_id,
                        start_ns,
                        end_ns: now,
                        direction: if now_side > 0 {
                            Direction::LeftToRight
                        } else {
                            Direction::RightToLeft
                        },
                        motion_checked: frame.motion.is_some(),
                    });
                }
            }
        }
        Ok(events)
    }

    /// Keeps an identity only for a one-to-one overlap. Contested tracks are
    /// dropped so a swap cannot look like a crossing.
    fn associate_vehicles(&mut self, frame: &Frame) -> Vec<(u64, [f64; 4])> {
        let boxes: Vec<[f64; 4]> = frame
            .vehicles
            .iter()
            .filter(|v| v.confidence >= self.config.min_vehicle_confidence)
            .map(|v| v.bbox)
            .collect();
        let overlaps: Vec<Vec<usize>> = boxes
            .iter()
            .map(|b| {
                (0..self.tracks.len())
                    .filter(|&i| iou(*b, self.tracks[i].bbox) >= self.config.min_iou)
                    .collect()
            })
            .collect();
        let mut claims = vec![0usize; self.tracks.len()];
        overlaps.iter().flatten().for_each(|&i| claims[i] += 1);
        let contested: Vec<u64> = overlaps
            .iter()
            .filter(|o| o.len() > 1 || o.iter().any(|&i| claims[i] > 1))
            .flatten()
            .map(|&i| self.tracks[i].id)
            .collect();

        let mut result = Vec::new();
        let mut fresh = Vec::new();
        for (bbox, o) in boxes.into_iter().zip(overlaps) {
            match o.as_slice() {
                [i] if claims[*i] == 1 => {
                    let track = &mut self.tracks[*i];
                    track.bbox = bbox;
                    track.seen_ns = frame.capture_ns;
                    result.push((track.id, bbox));
                }
                _ => {
                    self.next_track += 1;
                    fresh.push(Track {
                        id: self.next_track,
                        bbox,
                        seen_ns: frame.capture_ns,
                    });
                    result.push((self.next_track, bbox));
                }
            }
        }
        self.tracks.retain(|t| !contested.contains(&t.id));
        self.sides.retain(|(t, _), _| !contested.contains(t));
        self.tracks.extend(fresh);
        result
    }

    /// Same one-to-one rule for markings. A kind change starts a new identity.
    fn associate_lines(&mut self, frame: &Frame) -> Vec<(u64, Lane)> {
        let lanes: Vec<&Lane> = frame
            .lanes
            .iter()
            .filter(|l| l.confidence >= self.config.min_lane_confidence)
            .collect();
        let near: Vec<Vec<usize>> = lanes
            .iter()
            .map(|lane| {
                (0..self.lines.len())
                    .filter(|&i| {
                        shift(lane, &self.lines[i].lane)
                            .is_some_and(|d| d <= self.config.max_lane_shift)
                    })
                    .collect()
            })
            .collect();
        let mut claims = vec![0usize; self.lines.len()];
        near.iter().flatten().for_each(|&i| claims[i] += 1);
        let replaced: Vec<u64> = near
            .iter()
            .zip(&lanes)
            .flat_map(|(n, lane)| {
                n.iter().copied().filter(|&i| {
                    n.len() > 1 || claims[i] > 1 || self.lines[i].lane.kind != lane.kind
                })
            })
            .map(|i| self.lines[i].id)
            .collect();

        let mut result = Vec::new();
        let mut fresh = Vec::new();
        for (lane, n) in lanes.into_iter().zip(near) {
            match n.as_slice() {
                [i] if !replaced.contains(&self.lines[*i].id) => {
                    let line = &mut self.lines[*i];
                    line.lane = lane.clone();
                    line.seen_ns = frame.capture_ns;
                    result.push((line.id, lane.clone()));
                }
                _ => {
                    self.next_line += 1;
                    fresh.push(Line {
                        id: self.next_line,
                        lane: lane.clone(),
                        seen_ns: frame.capture_ns,
                    });
                    result.push((self.next_line, lane.clone()));
                }
            }
        }
        self.lines.retain(|l| !replaced.contains(&l.id));
        self.sides.retain(|(_, l), _| !replaced.contains(l));
        self.lines.extend(fresh);
        result
    }
}

/// Linear interpolation; no extrapolation beyond the visible marking.
fn x_at(lane: &Lane, y: f64) -> Option<f64> {
    lane.points.windows(2).find_map(|w| {
        let ([x0, y0], [x1, y1]) = (w[0], w[1]);
        (y0..=y1)
            .contains(&y)
            .then(|| x0 + (x1 - x0) * (y - y0) / (y1 - y0))
    })
}

/// Mean horizontal distance over the shared vertical range.
fn shift(a: &Lane, b: &Lane) -> Option<f64> {
    let top = a.points.first()?[1].max(b.points.first()?[1]);
    let bottom = a.points.last()?[1].min(b.points.last()?[1]);
    if top >= bottom {
        return None;
    }
    let mut total = 0.0;
    for i in 0..5 {
        let y = (top + (bottom - top) * f64::from(i) / 4.0).min(bottom);
        total += (x_at(a, y)? - x_at(b, y)?).abs();
    }
    Some(total / 5.0)
}

fn iou(a: [f64; 4], b: [f64; 4]) -> f64 {
    let area = |r: [f64; 4]| (r[2] - r[0]) * (r[3] - r[1]);
    let inter =
        (a[2].min(b[2]) - a[0].max(b[0])).max(0.0) * (a[3].min(b[3]) - a[1].max(b[1])).max(0.0);
    let union = area(a) + area(b) - inter;
    if union > 0.0 {
        inter / union
    } else {
        0.0
    }
}
