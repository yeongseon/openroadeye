# Architecture decision record

Dated 2026-12-22. Accepted direction means chosen to investigate; implementation and performance are not proven.

| ID | Status | Decision and why | Alternatives / reversal trigger |
| --- | --- | --- | --- |
| ADR-001 | direction accepted | Flutter UI, Rust shared event core, Python/uv research. Reuse one contract and event implementation across Android/iOS and offline evaluation. | Separate native apps: simpler initial integration but duplicate UI/logic. C++ core: mature vision ecosystem but Rust memory-safety and Python bindings preferred. Revisit if device bridge/toolchain spike fails sustained gates. |
| ADR-002 | direction accepted | Native camera and model runtime; bridge structured observations/results rather than frame copies. | Dart frame streaming: easy prototype but measure copies/GC; use only if demonstrated. Pure Rust camera/ML stack: too many platform-specific risks initially. |
| ADR-003 | candidate | flutter_rust_bridge + PyO3/maturin; separate native thin ABI. | Direct dart:ffi/JNI or generated bindings if packaging/lifecycle issues. Do not wrap every runtime via Rust prematurely. |
| ADR-004 | candidate | CPU baseline with MediaPipe EfficientDet-Lite0 INT8, lightweight lane model alternatives, LiteRT or platform runtime; optional Korean OCR. | Large VLM not required; Core ML for iOS if compatible; candidate choice based on accuracy, sustained speed, artifacts and rights, not brand. |
| ADR-005 | accepted constraint | Installed app operates offline; no required backend, GPS, permanent identifiers or automatic reports. | Distributed collection is out of scope. |
| ADR-006 | accepted constraint | Korean initial domain, global synthetic fixtures; raw restricted data never published. | No model or dataset redistribution by assumption; approval gate. |
| ADR-007 | proposal | Apache-2.0 for original code after ownership/license review; third-party components and artifacts separately documented. | MIT or another approved license; owner approval required. This record grants no license. |
| ADR-009 | accepted for v1 | Optional `session_id` and `capture` geometry in the header; synchronous bounded results, no queue. Keeps existing wire input valid. | A version bump if a required field is ever added; a queue only if a producer and consumer run at different rates. |
| ADR-008 | proposal | Preserve pre-existing baseline, single integration PR per coherent batch, lightweight checks; expensive device/training tasks manual. | Split if unrelated/conflicting changes or security fixes. No new paid infrastructure without approval. |

Change protocol: record date, alternatives, evidence, consequences, rollback and issue/PR. A failed experiment is a valid result. Do not silently replace the selected architecture or alter release acceptance criteria.
