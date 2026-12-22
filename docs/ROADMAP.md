# Roadmap and project management

Status 2026-12-22: source public. Existing Java Android PoC source compilation and 4 tests recorded; full APK and physical-device validation not verified. Target Flutter/Rust/Python architecture not implemented. No dataset acquisition or training. No release date commitment until evidence exists.

## Work queue (issue tracker is authoritative)
| Order | Issue | Prerequisite / completion |
| --- | --- | --- |
| Now, parallel | [#9 Design](https://github.com/yeongseon/openroadeye/issues/9) | review this docs PR; no runtime change |
| Now, parallel | [#2 Baseline build](https://github.com/yeongseon/openroadeye/issues/2) | build/install legacy APK |
| Now, parallel | [#6 Rights and privacy](https://github.com/yeongseon/openroadeye/issues/6) | license decision and component/data audit; source already public |
| Now, parallel | [#7 Contributor/CI](https://github.com/yeongseon/openroadeye/issues/7) | doc checks, safe lightweight workflows; no unchecked APK upload |
| Baseline | [#3 Device metrics](https://github.com/yeongseon/openroadeye/issues/3) | #2; baseline first then new app on each claimed platform |
| Baseline | [#5 Crossing evaluation](https://github.com/yeongseon/openroadeye/issues/5) | #2/#3; independent labeled cases; rights gate for restricted data |
| Baseline | [#4 OCR evaluation](https://github.com/yeongseon/openroadeye/issues/4) | #2/#3; optional, can disable |
| Shared core | [#10 Rust/replay](https://github.com/yeongseon/openroadeye/issues/10) | #9; Rust/Dart/Python fixtures and bindings |
| Data | [#12 Python/data](https://github.com/yeongseon/openroadeye/issues/12) | #9; #6 before restricted data; #10 for shared replay |
| App | [#11 Flutter/Android](https://github.com/yeongseon/openroadeye/issues/11) | #9/#10, baseline #2/#3; rights gate |
| App | [#14 iOS parity](https://github.com/yeongseon/openroadeye/issues/14) | #9/#10/#11 contract; investigate concurrently, iPhone gate independently |
| Models | [#13 compact models](https://github.com/yeongseon/openroadeye/issues/13) | #12/#5 baseline, #6; compare on mobile, then rerun #3/#5/#4 where affected |
| First experimental release | [#8 v0.1](https://github.com/yeongseon/openroadeye/issues/8) | #6/#7, baseline + #10/#11, controlled #3/#5, #4 optional, #13 decision; iOS claim only if #14 completes |
| Future usefulness | [#15 local review](https://github.com/yeongseon/openroadeye/issues/15) | #8 review; local clip privacy and usability gate |
| Outreach | [#16 contest/demo](https://github.com/yeongseon/openroadeye/issues/16) | gather evidence throughout; release/docs; verify 2027 rules when announced |

[#1](https://github.com/yeongseon/openroadeye/issues/1) is the tracking issue, stay open until release review. #13 is not a mandatory training commitment: if baseline suffices, document decision; if data rights block, only an approved baseline can be considered. No release claim for iOS without device evidence; owner approval needed to narrow a planned cross-platform release to Android-only or another reduced scope.

## Familiar workflow
- One actionable issue per coherent outcome; titles use conventional area prefixes (not milestone codes). Body: context, dependencies, scope/non-scope, measurable acceptance, evidence and rollback. Open issue numbers provide stable references; avoid duplicated tracking lists.
- Use the issue tracker and this dependency map as a simple board; no mandatory GitHub Projects or paid service. Start only ready work. A single active integration PR per coherent release/work package; do not merge unrelated work into it. Review external contributor PRs independently. Avoid force-push; add local commits and push once when review-ready, except urgent fixes.
- Branch from current main; read AGENTS.md and related docs. Keep changes scoped. Commit with conventional messages and include issue number in PR; close issues only after acceptance and merged evidence. For partially-complete or failed tasks leave open with explicit blockers. No work is complete based solely on code generation.
- One status update per material checkpoint: result, actual tests, remaining work/blocker and next issue. No repetitive issue comments, fabricated metrics or private infrastructure.
- Use versioned ADR for architecture changes. Request owner decision for license, scope reduction, spending, new data access, permanent media storage, distribution or material changes. General toolchain requirements only in public docs.
- CI target: local-first formatting/lint/unit/synthetic replay; public standard hosted lightweight checks on relevant changes, read-only token, cancel superseded jobs, no secrets or restricted data, avoid privileged pull_request_target. Android/iOS full builds, model acquisition, hardware benchmarking and training manual/explicit; no paid runners or artifact upload by default. Existing manual Android workflow still uploads APK; do not dispatch it until #7 reviews and removes/guards unchecked upload. No workflow changes in design PR.
- Review one integration PR and squash-merge only after maintainer approval and required checks; no self-approval or bypass. Do not tag or release automatically.
- Public-source open development precedes release. License selection pending #6; do not claim Apache-2.0 licensed until approved and notices committed.

## Release and contest
Proposed v0.1 experimental: shared core, Android app physical gate, optional OCR only if validated; iOS supported only after its physical gate. Publish release notes with verified platform/device class, metrics/counts, known limitations, rights, model hashes and reproducible synthetic demo. Owner authorizes tag and any approved signed/checksummed artifacts. Later version goals: opt-in local event clips/review, regional policy profiles, additional events only after user demand and measurements. 2027 contest: maintain dated evidence, English/Korean docs and reproducible demo; actual schedule and eligibility pending official call. Never represent contest participation or winning as confirmed.
