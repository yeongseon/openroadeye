#!/usr/bin/env bash
# Builds the Rust bridge as a static library for the iOS app (macOS + Xcode + rustup).
# Output (git-ignored): apps/mobile/ios/Frameworks/openroadeye/<sdk>/libopenroadeye_mobile.a,
# the path ios/Flutter/OpenRoadEyeNative.xcconfig force-loads. arm64 only. Downloads nothing.
#
#   bash apps/mobile/tool/build_ios_native.sh                  # Apple-silicon simulator
#   SDK=iphoneos bash apps/mobile/tool/build_ios_native.sh     # device (needs signing to run)
#   SDK=both bash apps/mobile/tool/build_ios_native.sh
#   PROFILE=debug bash ...                                     # default: release
#   IOS_DEPLOYMENT_TARGET=15.0                                 # match ios/Runner.xcodeproj
#
# `cargo rustc --crate-type staticlib` is used so Cargo.toml keeps `cdylib` for Android
# and `rlib` for host tests.
set -euo pipefail

sdk="${SDK:-iphonesimulator}"
profile="${PROFILE:-release}"
export IPHONEOS_DEPLOYMENT_TARGET="${IOS_DEPLOYMENT_TARGET:-15.0}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../../.." && pwd)"

[ "$(uname -s)" = Darwin ] || { echo "iOS libraries must be built on macOS" >&2; exit 1; }
command -v xcrun >/dev/null || { echo "xcrun missing: install Xcode" >&2; exit 1; }
command -v cargo >/dev/null || { echo "cargo missing: install Rust via rustup" >&2; exit 1; }

case "$profile" in
  release) flag=(--release) ;;
  debug) flag=() ;;
  *) echo "PROFILE must be release or debug" >&2; exit 1 ;;
esac

build_one() {
  local plat="$1" triple
  case "$plat" in
    iphonesimulator) triple=aarch64-apple-ios-sim ;;
    iphoneos) triple=aarch64-apple-ios ;;
    *) echo "SDK must be iphonesimulator, iphoneos or both" >&2; exit 1 ;;
  esac
  rustup target list --installed | grep -qx "$triple" \
    || { echo "missing Rust target: rustup target add $triple" >&2; exit 1; }
  # Link against the selected Apple SDK, not whatever the Rust default is.
  SDKROOT="$(xcrun --sdk "$plat" --show-sdk-path)" \
    cargo rustc --manifest-path "$root/Cargo.toml" --locked ${flag[@]+"${flag[@]}"} \
    -p openroadeye-mobile --lib --crate-type staticlib --target "$triple"
  local lib="$root/target/$triple/$profile/libopenroadeye_mobile.a"
  [ -f "$lib" ] || { echo "not produced: $lib" >&2; exit 1; }
  local dest="$here/../ios/Frameworks/openroadeye/$plat"
  mkdir -p "$dest"
  cp "$lib" "$dest/libopenroadeye_mobile.a"
  # The generated FRB entry points must be present for ExternalLibrary.process().
  # Use Mach-O symbols even when an archive member contains newer Rust LLVM bitcode.
  local syms
  syms="$(xcrun nm --no-llvm-bc -gU "$dest/libopenroadeye_mobile.a" 2>/dev/null)"
  for s in frb_pde_ffi_dispatcher_primary frb_get_rust_content_hash; do
    grep -q "_$s\$" <<<"$syms" || { echo "FRB symbol $s missing from $dest" >&2; exit 1; }
  done
  echo "built $dest/libopenroadeye_mobile.a ($triple, $profile)"
}

if [ "$sdk" = both ]; then
  build_one iphonesimulator
  build_one iphoneos
else
  build_one "$sdk"
fi
