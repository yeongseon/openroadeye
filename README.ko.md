# OpenRoadEye

**안전한 도로를 위한 온디바이스 AI.**

전방에 안전하게 고정한 스마트폰이 다른 차량의 실선 횡단 후보를 로컬에서 찾고, 향후 사용자가 주행을 마친 뒤 필요한 장면을 확인하도록 돕는 실험 프로젝트입니다. 대한민국 도로 환경으로 시작하되, 공통 엔진과 테스트 방식은 다른 지역에도 적용할 수 있도록 설계합니다.

[English README](README.md) · [설계 문서](docs/README.md) · [개발 계획](docs/ROADMAP.md) · [검증 기록](VALIDATION.md)

## 현재 상태 (2026-12-22)
- GitHub 저장소 공개 완료. 코드 라이선스는 Apache-2.0 제안 상태이며 확정 전입니다.
- 기존 Java Android PoC: CameraX, EfficientDet-Lite0 INT8(CPU), 광학적 차선 휴리스틱, ML Kit 한국어 OCR. [Android CI 변경안](https://github.com/yeongseon/openroadeye/pull/18)에서 디버그 APK 빌드와 단위 테스트를 확인했습니다. 실기기 설치와 실시간 성능은 검증이 필요합니다.
- 목표: Flutter 공통 UI + Rust 공통 엔진 + Python/uv 모델 개발 + Android/iOS 네이티브 카메라·추론. [Rust 공통 엔진](docs/CORE.md)의 합성 재생을 Python과 Flutter/Dart에서 실행할 수 있습니다. Flutter 연동 검증은 Linux 데스크톱에서 진행했고, 모바일 패키징과 iOS 검증은 남아 있습니다.
- 국내 AI-Hub 데이터는 후보이며 다운로드·학습하지 않았습니다. 데이터 원본·실제 촬영 영상은 공개 저장소에 포함하지 않습니다.

## Android PoC 설치
JDK 17, Android SDK 35, Android 8.0 이상 후면 카메라 기기를 준비합니다. 최초 빌드 시 의존성과 체크섬 검증된 모델 다운로드가 필요합니다.

```sh
sh gradlew --no-daemon :app:assembleDebug :app:testDebugUnitTest
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

Windows는 gradlew.bat를 사용합니다. 위 절차의 설치 단계는 Android 실기기에서 확인해야 합니다. 구 버전 앱 이름·패키지 식별자가 남아 있습니다. APK를 검증 없이 배포하지 않습니다.

정차 상태에서 합성 번호판 또는 사용 허가된 장면으로 시험하고 비행기 모드도 검증합니다. 운전자 시야와 에어백을 가리지 않으며 운전 중 앱 조작은 하지 않습니다. 실제 주행 테스트는 동승자가 담당합니다. 현재 화면 표시뿐이며 녹화·서버 업로드·GPS·자동 신고가 없습니다. 후보는 위반 확정이 아닙니다.

## 개발 원칙
1. 실기기 기준선부터 측정합니다.
2. Rust 공통 이벤트 계약과 Flutter 앱을 두 플랫폼에서 검증합니다.
3. 국내 데이터의 사용권과 라벨을 확인한 뒤 경량 모델의 효과를 비교합니다.
4. 실제 검증된 플랫폼과 기능만 출시합니다. 이벤트 영상 저장과 수동 검토는 후속 단계입니다.

[기여 방법](CONTRIBUTING.md) · [개인정보와 안전](docs/PRIVACY.md) · [보안 제보](SECURITY.md)
