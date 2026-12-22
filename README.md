# OpenRoadEye

**On-device AI for safer roads.**

Find the moment another vehicle may have crossed a solid lane line, right on your phone.

OpenRoadEye is an experimental road perception project for smartphones. Our first goal is to help drivers in South Korea find a possible solid-line crossing after a trip without searching an entire recording. The phone should do the analysis locally. A person reviews the result.

**지금은 Android 실험 단계입니다.** 앞차가 실선을 넘은 듯한 순간을 스마트폰에서 찾아 주행 후 확인하는 것이 목표입니다. 현재 앱은 카메라 화면에 분석 결과만 표시합니다. 영상을 저장하거나 신고하지 않으며, 위반 여부를 확정하지 않습니다.

[한국어 사용 안내](README.ko.md) · [Documentation](docs/README.md) · [Validation records](VALIDATION.md) · [Project plan](https://github.com/yeongseon/openroadeye/issues/1)

## What works in the source today

The Java/CameraX proof of concept is the comparison baseline. The [shared Rust core](docs/CORE.md) also runs synthetic replay through Python and a Flutter/Dart bridge validated on Linux desktop.

| Component | Current implementation | What remains to be tested |
| --- | --- | --- |
| Camera | CameraX, landscape, requests Full HD and keeps the latest frame | Negotiated resolution, sustained speed and heat |
| Vehicles | MediaPipe EfficientDet-Lite0 INT8 on CPU, one target tracked by bounding-box overlap | Identity switches, occlusion and multiple vehicles |
| Lane markings | Brightness, color and continuity heuristic with relative target movement | Solid vs dashed lines, bends, shadows and camera motion |
| Korean plates | Bundled ML Kit OCR on the lower part of the vehicle, approximately once a second | Exact text, readability and correct vehicle association |

Source compilation and four focused unit tests are recorded in [VALIDATION.md](VALIDATION.md). The [Android CI candidate](https://github.com/yeongseon/openroadeye/pull/18) built the debug APK and ran unit tests. Physical installation and on-road accuracy still need verification. The analysis request cap of 10 per second is not a measured frame rate. The prototype cannot provide driving guidance or establish a legal violation.

## Try the Android prototype

Use JDK 17, Android SDK 35, the included Gradle wrapper and an Android 8.0+ phone with a rear camera. Set ANDROID_HOME or configure the SDK in Android Studio. The first build needs internet access for dependencies and the [detector model](https://storage.googleapis.com/mediapipe-models/object_detector/efficientdet_lite0/int8/1/efficientdet_lite0.tflite). The build checks its SHA-256.

```sh
sh gradlew --no-daemon :app:assembleDebug :app:testDebugUnitTest
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

On Windows use `gradlew.bat` instead of `sh gradlew`. The **Android PoC build** workflow is manual; do not dispatch until the existing unchecked APK upload is reviewed in [#7](https://github.com/yeongseon/openroadeye/issues/7). Prefer local builds. Existing builds may still show the legacy app label, package ID and artifact names.

1. Start stationary, grant camera permission and use a synthetic plate or an authorized sample scene. Try airplane mode after installation.
2. Green marks the OCR target, blue marks other vehicles and yellow marks a possible line. Two matching OCR readings can still be wrong.
3. Stop before reviewing results. The performance summary excludes footage, plate strings and location. Share only anonymized measurements. A filmed screen does not validate on-road performance.

## How we will test it

The first comparison is simple. Can the phone tell a vehicle crossing a marking from a moving camera making it look that way? Compare video alone with synchronized phone motion sensors on the same scenarios. Keep an uncertain outcome when the line or vehicle cannot be tracked. Evaluate plate reading separately.

- Measure event precision, recall, false alarms per hour of normal driving and missed events. Split by trip before training or tuning.
- Measure sustained analysis rate, latency, thermal behavior and battery use. Report the device class and OS without identifying the owner.
- For OCR, report exact matches on readable cases, total coverage, rejected samples and wrong-vehicle matches. Never infer missing characters.

## Target architecture and roadmap

Flutter (Dart) provides the shared Android/iOS UI. Native Kotlin/Java and Swift adapters own cameras and device inference. Rust provides the reusable temporal perception/event core; Python with uv supports training and offline evaluation via PyO3. Flutter-Rust bindings carry small observations and results, not camera frames. The desktop bridge supports synthetic replay. The mobile app and platform packaging have separate validation gates. Model/runtime selection depends on device measurements and rights review.

1. Reproduce and benchmark the existing Android baseline.
2. Build the shared Rust contracts and Flutter shell; validate Android and iPhone independently.
3. Qualify Korean datasets, compare compact models, and evaluate event accuracy with held-out trips.
4. Review an experimental v0.1.0 release only for verified platforms. Explore opt-in local event review later.

See [architecture](docs/ARCHITECTURE.md), [model and data plan](docs/ML_DATA.md), and [release gates and issue order](docs/ROADMAP.md). No server, automatic reporting, public plate search or driving guidance is planned for the prototype.

## Data and open development

The current prototype uses pretrained components. We have not trained it on AI-Hub data. Candidate datasets, subject to access and permitted use review, include [lane markings #197](https://aihub.or.kr/aihubdata/data/view.do?dataSetSn=197), [traffic events #71555](https://aihub.or.kr/aihubdata/data/view.do?dataSetSn=71555), [lane use #628](https://aihub.or.kr/aihubdata/data/view.do?dataSetSn=628) and [vehicle plates #172](https://aihub.or.kr/aihubdata/data/view.do?dataSetSn=172). Check access, labels and reuse terms separately. CCTV plate images need validation against phone camera images.

This repository is public as of 2026-12-22. Publish measured results as they become available. Apache-2.0 is proposed for original code, pending review. No license is granted by this proposal. Model weights, datasets and APKs need separate redistribution checks. See [MediaPipe](https://developers.google.com/edge/mediapipe/solutions/vision/object_detector) and [ML Kit](https://developers.google.com/ml-kit/vision/text-recognition/v2/android).

See [CONTRIBUTING](CONTRIBUTING.md), [SECURITY](SECURITY.md) and [privacy and safety](docs/PRIVACY.md). Useful contributions include synthetic failure cases, anonymized performance reports and tests for bends or occlusions. Keep raw videos, faces, plates, location traces, credentials and private infrastructure details out of code, logs, issues and pull requests.

## 한국어 사용 안내

- 위 빌드 명령으로 설치한 뒤 정차 상태에서 휴대폰을 가로로 고정하고 카메라 권한을 허용합니다. 합성 번호판과 사용 허가를 받은 장면으로 먼저 시험합니다.
- 초록색은 번호판 인식 대상, 파란색은 그 외 차량, 노란색은 추정 차선입니다. 그림자, 가림, 곡선과 카메라 흔들림으로 오탐이 생길 수 있습니다.
- 운전 중에는 조작하지 마세요. 주행 시험은 동승자가 측정하고 운전자 시야와 에어백을 가리지 않도록 합니다.
- 종료 후 ‘성능 결과 복사’로 측정값을 확인합니다. 공개 이슈에는 식별 정보를 제거한 수치와 재현 절차만 올려 주세요.
- 현재 앱은 메모리에서 처리하며 GPS 수집, 녹화, 서버 업로드, 자동 신고 기능이 없습니다. 국내 공공데이터 학습과 iPhone 지원은 계획 단계입니다.
