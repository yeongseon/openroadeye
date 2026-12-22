# Repository instructions

- Read README.md, docs/README.md, docs/ARCHITECTURE.md, docs/ROADMAP.md and the issue before implementation. Current root Android app is Java, and remains the comparison baseline. Do not introduce Flutter/Rust/Python folders until the appropriate implementation issue.
- Public repository: never publish private development hardware, runner/infrastructure details, credentials, local paths, actual plates/faces/GPS/raw clips, restricted datasets or unapproved model artifacts. Use only approved synthetic fixtures in tests.
- Treat measured facts and targets separately; label not-run/failed tests honestly. Do not fabricate benchmark evidence, model training, iOS support or legal verdicts. Do not stage unlawful driving.
- Work from the latest main with one coherent integration PR per batch. Keep related changes together; local commits then one review-ready push when possible. No merge, release, automatic reporting, paid infrastructure, license selection or privacy-scope expansion without explicit authorization. No bypassing checks.
- Run the relevant local checks before sharing; document exact commands and outcomes. Current baseline uses JDK 17, Android SDK 35 and Gradle wrapper. Proposed future Rust/Flutter/uv commands must correspond to actual implemented files.
- Keep core deterministic and UI/runtime independent. Native camera owns frames, bounded queue, metadata bridge. Avoid new dependencies/crates unless justified; review license and model data terms. No runtime network by default.
- Public documentation English-first with Korean user README kept aligned. Update issue dependency map and relevant ADR/validation records with changed contracts. Do not close incomplete tasks or post repetitive status.
- Follow CONTRIBUTING.md and SECURITY.md.
