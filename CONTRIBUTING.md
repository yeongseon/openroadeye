# Contributing

Thank you for helping build an experimental on-device road perception project. Read [design docs](docs/README.md), [roadmap](docs/ROADMAP.md) and [privacy constraints](docs/PRIVACY.md) first. The code license is pending owner review; until resolved, discuss proposed changes and rights rather than assuming an open-source license grant.

## Good first contributions
Synthetic lane/vehicle/occlusion fixtures, deterministic replay, documentation corrections, localization and sanitized device benchmarks. Do not attach real plates, faces, raw road recordings, GPS, private infrastructure, credentials or restricted datasets. Never intentionally violate traffic rules for testing.

## Workflow
1. Search existing issues; agree on outcome and acceptance. New issues use context, reproduction (synthetic), dependencies, scope and evidence.
2. Branch from current main; keep changes coherent; read AGENTS.md. Run local tests relevant to changed code. Existing Java baseline build command is in README; future Rust/Flutter/Python tests are added with implementation, not assumed present.
3. Open one PR per coherent work package, link issue(s), list verified checks/failures/not-run and dependency/rights/privacy changes. Small external contributions can be reviewed independently.
4. Maintainer reviews, then squash merges approved changes; do not self-approve, bypass checks, upload private fixtures or distribute unreviewed binaries. Update validation records only with real evidence.

Use conventional area-scoped titles, English technical text (Korean clarification welcome). Respect others; no naming/shaming, unsafe footage or enforcement claims. Report security/privacy vulnerabilities privately as described in SECURITY.md.
