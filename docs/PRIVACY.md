# Privacy, safe use and threat model

Design constraints and release gates; not a legal certification or published consumer privacy notice. Actual platform SDK behavior and regional requirements must be checked before distribution. Current legacy Java app is designed for memory-only analysis and removes INTERNET permission in its manifest; verify merged manifest, SDK traffic and behavior on device (#2/#6).

## Data flow and minimization
| Data | v0.1 handling | never publish |
| --- | --- | --- |
| camera frames | native memory, bounded lifetime; preview + inference | raw frames, real traffic videos, faces, number plates |
| track IDs/observation timestamps | ephemeral session-only; clear at stop | persistent cross-trip tracking or precise route |
| optional OCR | new app off by default; authorized synthetic/controlled assessment; one track/event, ephemeral, no guessing | actual text in telemetry, clipboard, public fixtures or logs |
| diagnostics | aggregate stage counts/timings and anonymous device class/OS; user-controlled copy | identifiers, exact location, credentials, media |
| data/weights | local permitted processing, public synthetic fixtures only; explicit rights review for artifacts | restricted data, unapproved derived data or models |

No registration, backend, GPS, microphone, background camera, analytics SDK, crash-upload service or automatic reporting in v0.1. Request only necessary camera permissions. Verify on both OSes: backup exclusion where needed, network inactivity, privacy declarations, logs, screenshots, clipboard, dependencies and lifecycle cleanup. Do not purposefully identify people, collect vehicle histories or link events publicly.

## Threats and controls
- False attribution: conservative confidence/unknown result, stable association, optional OCR and no legal verdict. Test missed/wrong association and never join external identity databases.
- Exposure on device: do not store footage; clear memory on stop, avoid logging real identifiers; future storage opt-in and bounded.
- Sensitive contributor data: no raw videos, real plates or private infrastructure in issues, PRs, test artifacts, model cards or CI. Synthetic fixtures or redacted aggregate evidence.
- Dependency/model tampering: pin sources and versions, verify SHA-256 and license, inspect manifest, avoid untrusted binaries and use least-privilege CI.
- Driver distraction: parked setup/review; safely secure camera without blocking visibility or safety equipment; never prompt a driver to operate the app while moving. Passenger handles on-road trials. Not assisted driving or enforcement software.

## Future local review (#15)
Opt-in event buffer and candidate clips only after a privacy/recording/export requirements review. Propose bounded in-memory pre/post buffer, app-private encrypted local storage if appropriate, no sync/backup, expiry/quota controls, delete/export confirmation. Retention and legal requirements are open decisions. Deliberate selected export with preview/redaction; no auto-submission. Evaluate storage, crashes, deletion, unauthorized access, low-storage and false identification first. A later public app needs a truthful privacy notice and terms matching actual functionality and jurisdiction.
