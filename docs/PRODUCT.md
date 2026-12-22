# Product specification

Status: proposed implementation scope, 2026-12-22.

## Problem and user
A driver may have hours of footage but little time to review it. OpenRoadEye should identify potentially relevant moments using the mounted phone itself, without sending road footage to an external service. Korea is the first validation domain; the project is intended for ordinary users and open contributors, not enforcement agencies.

## Experimental v0.1
| Requirement | Acceptance |
| --- | --- |
| R1 local perception | camera preview and candidate overlay; offline from an installed build; no mandatory account or server |
| R2 candidate | detect a possible crossing of a visible solid line by a stable vehicle track; classify unknown, do not assert legality |
| R3 optional Korean OCR | explicit opt-in; associated with one event/track, reject unreadable or ambiguous text; no persistent plate log; remove from release if validation fails |
| R4 safe UX | stationary setup and start/stop; passive preview while capturing; no interactive alerts, no gamification |
| R5 diagnostics | show actual FPS, latency, dropped frames, runtime, availability and warnings; sanitized aggregate export only |
| R6 parity | shared UI/core and fixtures; Android and iOS have separate tested-device claims |
| R7 public reproducibility | synthetic replay without data access, reproducible source instructions, model rights reviewed |

The current legacy Java Android PoC displays live estimates only. The new app will initially preserve that limited user value while proving cross-platform operation. It is not yet a usable post-trip reporting utility.

## User flows
1. Park: explain camera permission and offline processing, ensure safe mounting, choose synthetic replay or camera session. Number reading is off by default in the new app.
2. Capture: show passive status; process a bounded stream; unknown markings, unstable tracks or unsupported runtime result in an uncertain/unavailable state. No interaction is expected while moving.
3. Stop: terminate camera/worker sessions, clear ephemeral identifiers and memory buffers, present sanitized aggregate diagnostics.
4. Subsequent release only: explicit opt-in to candidate-only local clips; user reviews or discards after parking, then may deliberately export a selected redacted clip. Default retention, quota and jurisdiction review require approval. No automatic reporting.

## Exclusions
No legal verdict, autonomous vehicle control, collision warning or driver-assistance safety claim; no public plate lookup, persistent vehicle identity, background monitoring, cloud training by the app, centralized video collection, automatic submissions, crowdsourced accusation feed or paid server. Other violations, countries, public SDK, dashcam hardware integration and monetization are backlog decisions, not v0.1 commitments.

## Value and success
Primary technical success is sustained offline perception with measured precision and known failure cases. Product success after clip review exists is less time spent finding relevant moments with few mistaken candidates; test by voluntary anonymous task-based comparison. Global adoption is earned by reproducible builds, docs, fixture contributions and credible independent device reports, not promised star counts.
