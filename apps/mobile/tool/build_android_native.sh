#!/usr/bin/env bash
# Builds libopenroadeye_mobile.so for Android ABIs into android/app/src/main/jniLibs
# (git-ignored). Requires cargo-ndk, an Android NDK (ANDROID_NDK_HOME) and the Rust
# Android targets. Nothing is downloaded or installed by this script.
#
#   ABIS="arm64-v8a" bash apps/mobile/tool/build_android_native.sh
#   ABIS="arm64-v8a armeabi-v7a x86_64" ANDROID_PLATFORM=24 bash ...
set -euo pipefail

abis="${ABIS:-arm64-v8a}"
platform="${ANDROID_PLATFORM:-24}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
out="$here/../android/app/src/main/jniLibs"

command -v cargo-ndk >/dev/null || { echo "cargo-ndk missing: cargo install cargo-ndk --locked" >&2; exit 1; }
[ -n "${ANDROID_NDK_HOME:-}" ] || { echo "ANDROID_NDK_HOME is not set" >&2; exit 1; }

args=()
for abi in $abis; do
  case "$abi" in
    arm64-v8a) triple=aarch64-linux-android ;;
    armeabi-v7a) triple=armv7-linux-androideabi ;;
    x86_64) triple=x86_64-linux-android ;;
    x86) triple=i686-linux-android ;;
    *) echo "unknown ABI: $abi" >&2; exit 1 ;;
  esac
  rustup target list --installed | grep -qx "$triple" \
    || { echo "missing Rust target: rustup target add $triple" >&2; exit 1; }
  args+=(-t "$abi")
done

cd "$root"
cargo ndk "${args[@]}" --platform "$platform" -o "$out" \
  build --locked --release -p openroadeye-mobile
echo "built into $out"
