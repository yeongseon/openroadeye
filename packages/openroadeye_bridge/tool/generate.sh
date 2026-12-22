#!/usr/bin/env bash
# Regenerates Rust + Dart glue from crates/mobile_bridge/src/api.rs.
# Requires flutter_rust_bridge_codegen 2.13.0 on PATH (exact match with the crate pin)
# and `flutter pub get` already run in packages/openroadeye_bridge.
set -euo pipefail
cd "$(dirname "$0")/../../.."   # repo root; codegen rejects `..` in paths
test "$(flutter_rust_bridge_codegen --version)" = "flutter_rust_bridge_codegen 2.13.0"
flutter_rust_bridge_codegen generate \
  --rust-root crates/mobile_bridge \
  --rust-input crate::api \
  --rust-output crates/mobile_bridge/src/frb_generated.rs \
  --dart-output packages/openroadeye_bridge/lib/src/rust \
  --dart-root packages/openroadeye_bridge \
  --dart-entrypoint-class-name OpenRoadEyeBridge \
  --no-web --no-build-runner --no-add-mod-to-lib
