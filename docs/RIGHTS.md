# Component rights matrix

Engineering inventory dated 2026-12-23 for #24. It is not legal advice and grants no license. **The original code has no license yet: Apache-2.0 is a proposal that needs the owner's decision.** Nothing here approves distributing an APK, model or dataset.

"Metadata" means the license field of the locked package. "Not verified" means the upstream terms were not opened for this inventory.

| Component | Version | Terms | Evidence | Binary redistribution |
| --- | --- | --- | --- | --- |
| Original code and docs | this repository | none granted | no LICENSE file | blocked until decided |
| serde, serde_json, pyo3 | 1.0.230, 1.0.157, 0.28.3 | MIT OR Apache-2.0 | metadata | notices needed |
| flutter_rust_bridge | 2.13.0 | MIT | metadata (Rust crate) | notices needed |
| Other Rust crates | `Cargo.lock` | permissive expressions (MIT, Apache-2.0, Zlib, Unlicense, 0BSD, Unicode-3.0, LLVM exception) | metadata | notices need generating |
| allo-isolate | 0.1.27 | license file instead of an SPDX field | crate `LICENSE` | review the file |
| pytest (development only) | `uv.lock` | MIT | metadata | not shipped |
| Gradle wrapper (legacy app) | 8.9 | Apache-2.0 expected | not verified; wrapper checksum is validated in CI | keep upstream notices |
| AndroidX Activity, CameraX (legacy app) | 1.9.3, 1.4.2 | Apache-2.0 expected | not verified | review |
| MediaPipe Tasks Vision | 0.10.21 | Apache-2.0 expected | not verified | review, including bundled native libraries |
| ML Kit Korean text recognition | 16.0.1 | proprietary [ML Kit Terms](https://developers.google.com/ml-kit/terms) | terms page | review before any distribution |
| JUnit (test only) | 4.13.2 | EPL-1.0 expected | not verified | not shipped |
| CameraX core, camera2, lifecycle, view (`apps/mobile`) | 1.4.2 | Apache-2.0 expected | not verified | review |
| Android Gradle Plugin, Kotlin plugin, Gradle (`apps/mobile`) | 9.3.1, 2.4.20, 9.5.0 | Apache-2.0 expected | not verified | build tools; the Kotlin standard library is packaged and needs notices |
| Flutter SDK and engine | not pinned; `apps/mobile` requires Dart ^3.14.4 | BSD-3-Clause expected, with bundled third-party notices | not verified | generate notices |
| material_ui, cupertino_ui | 1.14.0, 1.1.8 | unknown | not verified; package pages were not reachable | review before distribution |
| Other Dart packages | `apps/mobile/pubspec.lock`, `packages/openroadeye_bridge/pubspec.lock` | unknown | not verified | generate notices |
| EfficientDet-Lite0 INT8 model | SHA-256 pinned in `app/build.gradle` | Apache-2.0 expected | third-party mirrors state it; the MediaPipe download itself was not verified | unresolved; downloaded at build, not committed |
| AI-Hub datasets | none acquired | see [DATA_ACCESS.md](DATA_ACCESS.md) | official pages | blocked |

## Findings to act on
- ML Kit's terms say input is processed on the device, but the APIs also send performance and usage metrics to Google, and the app developer must inform users. The legacy APK removes `INTERNET`, yet this has not been observed on a device. [PRIVACY.md](PRIVACY.md) says no analytics SDK in v0.1, and `apps/mobile` does not include ML Kit today. Either keep it out or revise that statement and disclose it.
- The packaged APK contains `ACCESS_NETWORK_STATE`, added by a dependency.
- Before distribution: verify the "expected" rows at their pinned versions, generate third-party notices and add LICENSE after the owner's decision.
