# OpenRoadEye mobile (issue #11, local candidate)

Minimal Flutter shell: Start/Stop, a passive rear-camera preview, bounded diagnostic counts, and a candidate list produced by an **explicit synthetic replay** through the real Rust bridge (#19). It detects nothing: no model, OCR, audio, storage, network, reporting or footage. Candidates are synthetic visual candidates, never legal determinations.

## Status

| Item | State |
| --- | --- |
| Linux Flutter analysis and tests | No analysis issues and 51 tests passed (includes the iOS gateway tests and the real-bridge replay with an unsupported camera) |
| Linux Rust integration | Native library replay matched the canonical solid-crossing fixture |
| Android arm64 debug APK (SDK 36) | Built with the Rust shared library and verified CameraX classes |
| Android permissions | APK contains the camera and internal receiver permissions. INTERNET is absent |
| Android API 34 emulator, airplane mode | Both APKs installed and launched. The Flutter app displayed the synthetic candidate, started virtual camera preview, reported frames and returned to Ready after Stop |
| Real device preview, lifecycle, performance, thermal | **not run (pending)**; gated on a real device and #3/#6 |
| iOS binding (#14) | Xcode 27 built an unsigned arm64 simulator app with both Rust FFI entry points in its debug image. Linux app tests passed (51). iOS 26.2 simulator replay returned one left-to-right candidate through the linked Rust bridge. Physical iPhone validation is pending |

## Layout

- `lib/src/camera/camera_gateway.dart`: platform-agnostic `CameraGateway` (permission, start, stop, polled `CameraDiagnostics`, preview widget). A Swift implementation (#14) implements the same contract.
- `lib/src/camera/android_camera_gateway.dart`: MethodChannel `openroadeye/camera` + `AndroidView` of a native `PreviewView`.
- `lib/src/session_controller.dart`: lifecycle state machine with a generation counter.
- `lib/src/replay/`: `ReplayEngine` over the real bridge; the synthetic replay is byte-identical to `fixtures/replay/solid_crossing.jsonl` (checked by test).
- `android/app/src/main/kotlin/.../CameraSession.kt`, `OpenRoadEyeCameraPlugin.kt`: CameraX session and channel/platform-view glue.

## Runtime guarantees (asserted)

- Frames stay native. Dart only receives `analyzedFrames`, `width`, `height`, `previewStreaming`, each clamped (`android_gateway_test.dart`). No image buffer is copied or sent.
- Android analysis uses `STRATEGY_KEEP_ONLY_LATEST`; the analyzer only counts and closes every `ImageProxy` in `finally` (code review only; not executed).
- Stale starts cannot resurrect a stopped or disposed session. Dart side: generation counter, tested for Stop during a pending native start, Stop during the permission prompt, a stale start finishing after a newer one, page disposal and backgrounding while pending (`home_page_test.dart`). Native side: the same generation rule in `CameraSession` (not executed).
- Backgrounding (`paused`/`detached`) stops the session; resuming never restarts it. `inactive` is ignored because the permission dialog triggers it.
- If a poll reports the preview is no longer streaming, the UI moves to the error state.
- Stop clears candidates and diagnostics. At most one diagnostics poll is in flight; the candidate list is capped at 16.
- Only `CAMERA` is declared (`allowBackup=false`). `INTERNET` is removed from the merged manifest (`tools:node="remove"`), and the debug and profile manifests are intentionally empty so Flutter's tooling `INTERNET` is not re-added (hot reload/debugging over the network will not work). Verify every merged manifest with `aapt dump permissions` once built.

## Host commands

From the repository root, build the native library once, then:

```sh
cargo build --locked -p openroadeye-mobile
cd apps/mobile
flutter pub get --enforce-lockfile
flutter analyze
flutter test        # needs target/debug/libopenroadeye_mobile.so
```

Library location: `../../target/debug/libopenroadeye_mobile.so`, or `OPENROADEYE_BRIDGE_LIB=/path/to/libopenroadeye_mobile.so`. A missing library fails the integration test (`test/bridge_integration_test.dart`); it is not skipped. Widget and gateway tests use fakes and need no library: `flutter test test/home_page_test.dart test/android_gateway_test.dart`.

## Android arm64 build

```sh
rustup target add aarch64-linux-android
cargo install cargo-ndk --locked
ANDROID_NDK_HOME=/path/to/ndk ABIS="arm64-v8a" bash apps/mobile/tool/build_android_native.sh
```

The script writes into `android/app/src/main/jniLibs/` (git-ignored). It installs and downloads nothing, and no binary or SDK is bundled. CameraX is pinned to 1.4.2 in `android/app/build.gradle.kts`; the debug APK was built with this version. Min SDK is pinned to 24 and compile SDK to 36 (matching the script and CameraX). Only ARM64 is built and packaged; no global ABI filter is set, so pass the platform explicitly:

```sh
cd apps/mobile
flutter build apk --debug --target-platform android-arm64
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

## iOS simulator build (#14)

Same Dart `CameraGateway` and MethodChannel `openroadeye/camera` as Android, plus `isSupported` (rear camera present). The intended no-camera fallback presents the unavailable-camera state and leaves synthetic replay available. Linux tests exercise that fallback and real Rust replay.

- `lib/src/camera/channel_camera_gateway.dart`: shared channel layer. `android_camera_gateway.dart` and `ios_camera_gateway.dart` only add support detection and the preview (`AndroidView` / `UiKitView`, view type `openroadeye/camera_preview`).
- `ios/Runner/OpenRoadEyeCaptureDriver.swift`: AVFoundation session, latest-frame-only output, counters only, stops on `didEnterBackground`.
- `ios/Runner/OpenRoadEyeCameraPlugin.swift`: channel handler and preview factory, registered from `AppDelegate.didInitializeImplicitFlutterEngine` (UIScene lifecycle).
- `ios/Runner/Info.plist`: `NSCameraUsageDescription` only. No microphone, location, background modes or network keys.
- `tool/build_ios_native.sh` builds `libopenroadeye_mobile.a` (arm64) from the pinned Rust bridge with `cargo rustc --crate-type staticlib`, so `Cargo.toml` stays `cdylib` + `rlib` for Android and host tests. `ios/Flutter/OpenRoadEyeNative.xcconfig` force-loads it, keeps symbols (`STRIP_STYLE=non-global`, no dead-code stripping) and disables signing for the simulator. Dart loads it with `ExternalLibrary.process` (flutter_rust_bridge 2.13.0).

Mac verification (Flutter 3.50.4, Xcode, rustup with `aarch64-apple-ios-sim` and `aarch64-apple-ios`), from the repository root:

```sh
rustup target add aarch64-apple-ios-sim aarch64-apple-ios
bash apps/mobile/tool/build_ios_native.sh                 # SDK=both also builds the device library
cd apps/mobile
flutter pub get --enforce-lockfile
flutter build ios --simulator --debug --no-codesign
app=build/ios/iphonesimulator/Runner.app
image="$app/Runner"
if test -f "$app/Runner.debug.dylib"; then image="$app/Runner.debug.dylib"; fi
nm -gU "$image" | grep -E 'frb_pde_ffi_dispatcher_primary|frb_get_rust_content_hash'
plutil -p "$app/Info.plist" | grep -E "Usage|Background"
```

The arm64 iOS 26.2 simulator ran a smoke entrypoint using the app's camera gateway and replay engine. The camera was unavailable and the linked Rust engine returned one left-to-right candidate from the bundled synthetic fixture. Physical iPhone checks for preview, permission prompts, interruptions, background stop, signing and performance remain open.

## Open gates

Physical device validation against the Java baseline (#3), model and detector approval (#6), and physical iPhone validation. Debug packaging is verified for Android arm64 and the arm64 iOS simulator.

## 요약 (한국어)

Start/Stop, 후면 카메라 미리보기(프레임은 네이티브에만 존재), 제한된 진단 카운터, 명시적 합성 재생(Rust 브리지 #19) 후보 목록만 있는 최소 Flutter 앱입니다. 탐지·OCR·오디오·저장·네트워크는 없습니다. Linux 호스트에서 분석과 테스트 51개를 통과했습니다. Android arm64 디버그 APK에 Rust 라이브러리와 CameraX 클래스가 포함됐으며 인터넷 권한이 없는 것을 확인했습니다. API 34 에뮬레이터를 비행기 모드로 전환해 기존 앱과 Flutter 앱을 설치·실행하고, Flutter 합성 후보와 가상 카메라 시작·종료를 확인했습니다. iOS는 AVFoundation을 같은 Flutter 카메라 계약에 연결했습니다. 맥 Xcode 27에서 서명 없는 arm64 시뮬레이터 앱을 빌드하고 Rust FFI 심볼 두 개를 확인했습니다. iOS 26.2 시뮬레이터에서 Rust 합성 재생 결과로 좌→우 후보 1건을 확인했습니다. 실제 iPhone 검증은 남아 있습니다. Android 실기기 검증도 남아 있습니다.
