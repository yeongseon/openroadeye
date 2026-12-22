# Technical and prior-art research

A reference list for design evaluation, not an exhaustive prior-art search or patent clearance. Reviewed public documentation 2026-12-22; verify pinned compatibility at implementation.

| Reference | Design implication |
| --- | --- |
| [Flutter multi-platform](https://docs.flutter.dev/platform-integration), [FFI](https://docs.flutter.dev/interop/bind-native-code), [iOS setup](https://docs.flutter.dev/platform-integration/ios/setup) | shared Dart UI; native adapters and Xcode for iOS |
| [flutter_rust_bridge](https://pub.dev/packages/flutter_rust_bridge), [copy behavior](https://cjycode.com/flutter_rust_bridge/guides/types/translatable/zero-copy) | generated bindings; avoid assuming zero-copy for all directions |
| [PyO3](https://pyo3.rs/main/), [maturin](https://www.maturin.rs/) | reuse compiled Rust logic in Python offline evaluation |
| [MediaPipe Object Detector](https://developers.google.com/edge/mediapipe/solutions/vision/object_detector), [LiteRT](https://ai.google.dev/edge/litert) | baseline detector and runtime candidates; test platform/operator/delegate compatibility |
| [ML Kit Android](https://developers.google.com/ml-kit/vision/text-recognition/v2/android), [iOS](https://developers.google.com/ml-kit/vision/text-recognition/v2/ios) | Korean text recognition exists; not a validated plate system |
| [AI-Hub policy](https://aihub.or.kr/intrcn/guid/usagepolicy.do), [FAQ](https://aihub.or.kr/aihubnews/faq/list.do) | dataset access, attribution, use and redistribution gate |
| [AI-Hub candidate 71555](https://aihub.or.kr/aihubdata/data/view.do?dataSetSn=71555) | official domain-specific event data lead; exact label suitability must be checked |

## Preliminary comparison

| Existing work | What it demonstrates | Difference / limitation for OpenRoadEye |
| --- | --- | --- |
| [comma.ai openpilot](https://github.com/commaai/openpilot) | open driver-assistance software with vehicle integration | OpenRoadEye does not integrate with steering/braking or provide driver assistance; it uses an ordinary phone to find visual event candidates. Not a direct feature comparison. |
| [TuSimple lane benchmark](https://github.com/TuSimple/tusimple-benchmark/blob/master/doc/lane_detection/guideline.md) | lane geometry evaluation with frame-level lane points | geometry quality is useful but cannot establish solid marking classification, other-vehicle crossing events or mobile device accuracy. Review rights before any data use. |
| [AI-Hub traffic event dataset](https://aihub.or.kr/aihubdata/data/view.do?dataSetSn=71555) | Korean labeled traffic-event video research | dataset is not an end-user mobile product; exact target labels/access require review. |

These references identify adjacent work, not proof that no equivalent app exists. Further comparison must precede novelty claims.

## Comparative research backlog
Compare publicly documented camera/dashcam applications, open lane/vehicle perception projects, mobile edge inference benchmarks and public road-safety reporting workflows by scope, on-device/offline support, camera viewpoint, lane crossing semantics, local review, platform support, privacy, licenses and measured evidence. Distinguish commercial apps, research prototypes and reusable libraries. Do not copy proprietary UI/assets, claim novelty without evidence, or equate autonomous driving benchmarks with phone camera evidence. #12/#13 research results should include reproducible baselines and dated links; #16 can use the comparative evidence for contest positioning.
