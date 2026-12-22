# 검증 기록
- JDK 17 + JUnit 4.13.2 실제 실행: 4/4 단위테스트 통과 (OCR 포맷 정상/비정상, 합성 실선, 빈 이미지).
- EfficientDet-Lite0 INT8 모델 파일 다운로드 확인 및 소스 ZIP에 포함, Git 저장소에서는 공식 링크로 빌드 시 확보. SHA-256: 0720bf247bd76e6594ea28fa9c6f7c5242be774818997dbbeffc4da460c723bb
- 실제 안드로이드 기기, 주행 영상, 실제 번호판 성능 검증은 미수행.
- JDK 17로 실제 Android SDK 35 및 다운로드한 라이브러리 API를 사용하여 Java 소스 컴파일 성공.
- 전체 Gradle APK 패키징: 종전 환경의 의존성 다운로드 지연으로 미완료. CI는 수동으로 시작 가능하며 성공 여부 미확인.

## 2026-12-22 GitHub 호스팅 러너 빌드 (PR #18)
- JDK 17(Temurin), Gradle wrapper(검증 통과): `:app:assembleDebug :app:testDebugUnitTest` 성공.
- 패키징된 APK 권한: CAMERA, ACCESS_NETWORK_STATE, 앱 내부 DYNAMIC_RECEIVER 권한. INTERNET 없음.
- ABI: arm64-v8a, armeabi-v7a, x86, x86_64. 패키지 `kr.justice.poc` 0.1.0-poc(레거시 식별자 유지).
- APK는 업로드·배포하지 않음. 디버그 서명이 실행마다 달라 APK SHA-256은 해당 실행 로그에만 기록.
- 실기기 설치, 실행, 카메라 권한, 성능은 미검증.
