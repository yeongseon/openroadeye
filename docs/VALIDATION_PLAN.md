# Validation plan

All numbers below are proposed engineering gates, **not measured results**. Historical results stay in [VALIDATION.md](../VALIDATION.md). A public source repo is not a validated release.

## Benchmarks and measurements
| Gate | Proposed acceptance | Evidence |
| --- | --- | --- |
| Baseline build #2 | clean Gradle debug APK, 4 existing tests and any added tests; install/launch | source SHA, toolchain/SDK, APK SHA, permission/runtime report |
| Offline/lifecycle #3/#11/#14 | installed app works in airplane mode, no unexpected network attempts, clean stop/background/permission denial/rotation; 30 min without crash/ANR/severe thermal issue | physical device class/OS, tested scenarios, failures |
| Analysis | >=5 sustained analysis FPS for 30 min on each claimed device class; report p50/p95 capture-to-event and inference-stage latency, dropped/received/processed frames, memory peak/trend, battery delta, thermal status | 10 min warm-up run + 30 min measured run; actual negotiated resolution and active delegate; 60 min optional and safe only |
| Event #5 | controlled dataset >=50 independent positives + >=50 independent negatives; precision >=95%, recall >=80%, report false alarms per normal hour and duplicate rate | trip-level holdout, continuous ordinary driving, counts/uncertainty intervals and domain slices; exploratory target not general reliability |
| OCR #4 | >=100 labeled examples; >=95% exact match on human-readable set, zero wrong-vehicle matches in controlled set; disclose all-case exact match, coverage, rejected reads | synthetic/authorized samples and separate holdout; if not met disable feature, no guessing |
| Core #10 | deterministic expected outputs on identical synthetic fixtures through all bindings; fail closed on invalid data/lifecycle issues | cargo test, Dart/Python fixture replay, exact event labels/order, declared numeric tolerances |
| Model #13 | show improvement or explicitly retain baseline; no unacceptable regression on event gate | FP32 vs FP16/INT8, stage timings and sustained battery/heat, same inputs/settings and documented fallback |
| iOS #14 | same core/replay, independent physical iPhone capture/benchmark and platform parity report | no inference from simulator or Android |

Report p95 end-to-end delay using monotonic timestamps, including queue wait and event confirmation; stage latency cannot substitute for actual latency. Report both preview FPS and analysis FPS. Compute analysis FPS=processed frames / measured elapsed seconds. Log dropped frame rate with reason. Measure memory and battery under comparable screen brightness, charging status, ambient conditions, frame resolution and duration; do not publish private location or device identifiers. Count false alarms per hour on ordinary driving; 1+ hours of independent normal driving is an initial exploration target subject to permission and safe conditions. Include denominator, raw counts (not raw media), Wilson intervals for proportions and grouped/trip bootstrap where feasible. Report uncertainty separately and count abstentions/missing positives in recall; do not exclude challenging samples from primary metrics. OCR exact match is full string, readable subset criterion defined before scoring. Record wrong associations independently.

## Test protocol
1. Static synthetic fixtures, simulated interruptions and invalid observations. Build clean checkout, pin versions and model hashes. Confirm manifest/permissions and no unwanted network or backup.
2. Physical phone, safely stationary, then authorized replay. Test foreground/background, rotation, denied permission, interruption, low resources, no network, repeated sessions and thermal fallback. No in-drive interaction.
3. Where lawful and safe, independently labeled existing authorized driving samples or passenger-run trial; no staged infractions, no distraction. Test multiple natural conditions, without sharing identifying data. Compare camera-only and IMU on same group, not different routes.
4. Review error categories: line type, camera motion, occlusion, track swap, duplicate, OCR misassociation, time alignment, dropped frames. Keep ambiguous labels separate; preserve original grouping and never tune final test group.
5. Record fail/pass/not-run, build SHA, toolchain, runtime+model/config hash, anonymous device class/OS, actual resolution, sample sizes, protocol, measures, limitations and issue link. Publish only sanitized aggregate evidence.

## Release rule
Android physical gate is minimum for first experimental Android release. iOS claim needs its own completed #14 gate. If event metrics do not meet target, omit candidate feature or defer with owner decision; if OCR not ready omit/disable it. If data rights are unresolved do not use or bundle that data/weights; choose approved baseline or defer. Never claim legal accuracy, production readiness or general road safety from controlled metrics. #8 is the decision; an untested artifact cannot be released. No automated store deployment.
