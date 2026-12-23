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
    /// Markings at most this far apart in one frame form one boundary, so a
    /// double line is crossed once, after passing both markings.
    pub max_pair_gap: f64,
    pub min_iou: f64,
    /// Own turn rate above which all side history is discarded.
    pub max_yaw_rate_rad_s: f64,
    /// Minimum spacing of events for one vehicle and boundary.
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
            max_pair_gap: 0.06,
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

/// One marking, or several close ones such as a double line, ordered left to right.
#[derive(Debug, Clone)]
struct Boundary {
    lanes: Vec<Lane>,
}

impl Boundary {
    /// Kinds of the outer markings. A change starts a new identity.
    fn kinds(&self) -> (LaneKind, LaneKind) {
        (self.lanes[0].kind, self.lanes[self.lanes.len() - 1].kind)
    }

    /// Outer x positions at `y`, or None unless every marking is visible there.
    fn edges_at(&self, y: f64) -> Option<(f64, f64)> {
        let xs: Option<Vec<f64>> = self.lanes.iter().map(|l| x_at(l, y)).collect();
        let xs = xs?;
        Some((
            xs.iter().copied().fold(f64::INFINITY, f64::min),
            xs.iter().copied().fold(f64::NEG_INFINITY, f64::max),
        ))
    }

    /// Distance of the closest pair of markings.
    fn distance(&self, other: &Self) -> Option<f64> {
        self.lanes
            .iter()
            .flat_map(|a| other.lanes.iter().filter_map(move |b| shift(a, b)))
            .min_by(f64::total_cmp)
    }
}

#[derive(Debug, Clone)]
struct Line {
    id: u64,
    boundary: Boundary,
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
            for (line_id, boundary) in &lines {
                let (left_kind, right_kind) = boundary.kinds();
                if left_kind != LaneKind::Solid && right_kind != LaneKind::Solid {
                    continue;
                }
                // Road contact proxy: bottom centre of the box, not tyre positions.
                let Some((left_x, right_x)) = boundary.edges_at(bbox[3]) else {
                    continue;
                };
                let x = (bbox[0] + bbox[2]) / 2.0;
                let now_side: i8 = if x - right_x > self.config.hysteresis {
                    1
                } else if x - left_x < -self.config.hysteresis {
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
                if state.run > 0 && state.run_side != now_side {
                    // The previous observation was fully on the other side: the
                    // passage itself was not seen, so this may be another vehicle.
                    state.stable = 0;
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
                // The marking nearest the side the vehicle came from must be solid.
                let near_kind = if now_side > 0 { left_kind } else { right_kind };
                let crossed = state.stable != 0 && near_kind == LaneKind::Solid;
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

    /// Same one-to-one rule for boundaries. A kind change starts a new identity.
    fn associate_lines(&mut self, frame: &Frame) -> Vec<(u64, Boundary)> {
        let boundaries = group_markings(
            frame
                .lanes
                .iter()
                .filter(|l| l.confidence >= self.config.min_lane_confidence),
            self.config.max_pair_gap,
        );
        let near: Vec<Vec<usize>> = boundaries
            .iter()
            .map(|b| {
                (0..self.lines.len())
                    .filter(|&i| {
                        b.distance(&self.lines[i].boundary)
                            .is_some_and(|d| d <= self.config.max_lane_shift)
                    })
                    .collect()
            })
            .collect();
        let mut claims = vec![0usize; self.lines.len()];
        near.iter().flatten().for_each(|&i| claims[i] += 1);
        let replaced: Vec<u64> = near
            .iter()
            .zip(&boundaries)
            .flat_map(|(n, b)| {
                n.iter().copied().filter(|&i| {
                    n.len() > 1 || claims[i] > 1 || self.lines[i].boundary.kinds() != b.kinds()
                })
            })
            .map(|i| self.lines[i].id)
            .collect();

        let mut result = Vec::new();
        let mut fresh = Vec::new();
        for (boundary, n) in boundaries.into_iter().zip(near) {
            match n.as_slice() {
                [i] if !replaced.contains(&self.lines[*i].id) => {
                    let line = &mut self.lines[*i];
                    line.boundary = boundary.clone();
                    line.seen_ns = frame.capture_ns;
                    result.push((line.id, boundary));
                }
                _ => {
                    self.next_line += 1;
                    fresh.push(Line {
                        id: self.next_line,
                        boundary: boundary.clone(),
                        seen_ns: frame.capture_ns,
                    });
                    result.push((self.next_line, boundary));
                }
            }
        }
        self.lines.retain(|l| !replaced.contains(&l.id));
        self.sides.retain(|(_, l), _| !replaced.contains(l));
        self.lines.extend(fresh);
        result
    }
}

/// Joins markings that are within `max_gap` of each other, directly or through
/// a marking between them.
fn group_markings<'a>(lanes: impl Iterator<Item = &'a Lane>, max_gap: f64) -> Vec<Boundary> {
    let mut groups: Vec<Boundary> = Vec::new();
    for lane in lanes {
        let mut joined = Boundary {
            lanes: vec![lane.clone()],
        };
        let (near, far): (Vec<_>, Vec<_>) = groups
            .into_iter()
            .partition(|g| g.distance(&joined).is_some_and(|d| d <= max_gap));
        joined.lanes.extend(near.into_iter().flat_map(|g| g.lanes));
        groups = far;
        groups.push(joined);
    }
    for group in &mut groups {
        let reference = group.lanes[0].clone();
        group.lanes.sort_by(|a, b| {
            let offset = |l: &Lane| signed_shift(l, &reference).unwrap_or(0.0);
            offset(a).total_cmp(&offset(b))
        });
    }
    groups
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

/// Horizontal differences `a - b` at five heights of the shared vertical range.
fn differences(a: &Lane, b: &Lane) -> Option<[f64; 5]> {
    let top = a.points.first()?[1].max(b.points.first()?[1]);
    let bottom = a.points.last()?[1].min(b.points.last()?[1]);
    if top >= bottom {
        return None;
    }
    let mut out = [0.0; 5];
    for (i, d) in out.iter_mut().enumerate() {
        let y = (top + (bottom - top) * i as f64 / 4.0).min(bottom);
        *d = x_at(a, y)? - x_at(b, y)?;
    }
    Some(out)
}

/// Mean horizontal distance over the shared vertical range.
fn shift(a: &Lane, b: &Lane) -> Option<f64> {
    differences(a, b).map(|d| d.iter().map(|v| v.abs()).sum::<f64>() / 5.0)
}

/// Like [`shift`], negative when `a` is left of `b`.
fn signed_shift(a: &Lane, b: &Lane) -> Option<f64> {
    differences(a, b).map(|d| d.iter().sum::<f64>() / 5.0)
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
