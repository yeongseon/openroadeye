# 정의구현 Android PoC 0.1

스마트폰 후면 카메라를 전방 도로 쪽으로 설치해 **실기기에서 로컬 추론의 가능성을 검증**하는 프로토타입이다. 상용 신고·단속용 앱이 아니다. 자동 신고, 데이터 업로드, 추적 데이터베이스, 영구 영상 기록은 구현하지 않는다.

## 설치 및 실행
- Android 8.0(API 26) 이상 실기기, 후면 카메라.
- APK가 함께 제공되면 Android 기기에서 설치하거나 USB 디버깅 후 `adb install -r justice-poc-debug.apk`. 출처가 확인된 이 테스트 APK만 설치하고 테스트 후 삭제한다.
- 소스 빌드: JDK 17+, Android SDK 35, Gradle 8.9, Android Studio. SDK 위치는 Android Studio에서 설정하거나 ANDROID_HOME을 이용한다.
- `./gradlew :app:assembleDebug :app:testDebugUnitTest` (Windows: gradlew.bat). 결과: app/build/outputs/apk/debug/app-debug.apk.
- 앱을 가로 모드로 열고 정차 상태에서 테스트 시작. 카메라 권한을 허용한다.
- 초록색은 현재 OCR 대상 차량, 파란색은 기타 차량, 노란색은 실선 형태 추정선. FPS와 입력 해상도를 확인한다.
- 번호판 OCR은 현재 화면에서만 표시하며 형식과 연속 2회 일치는 정확도 보증이 아니다.
- 테스트 종료 후 '성능 결과 복사'를 누르면 기기/속도/횟수/온도 상태만 복사된다. 차량번호·위치·영상은 포함되지 않는다.
- 테스트 중 화면 조작 금지. 운전자 시야 및 에어백을 방해하지 않는 위치에 안전하게 고정한다. 처음에는 정차 상태에서 합성 번호판과 인쇄/재생한 예시 영상으로 검증하고, 실도로 시험에는 동승자가 측정을 담당한다.

## 구현 범위
- CameraX KEEP_ONLY_LATEST, FHD 요청(실제 기기 협상 해상도는 앱 화면에 표시).
- Google MediaPipe Tasks EfficientDet-Lite0 INT8 (COCO 차량 객체) CPU 기본 설정. 모델은 공식 주소에서 빌드 시 내려받고 SHA-256을 검증한다.
- Google ML Kit 한국어 OCR bundled (약 1초 간격, 차량 하부 원본 해상도 ROI, 2/3자리 숫자+한글+4자리 형식). 일반 OCR이므로 번호판 전용 정확도 검증 필요.
- 근접 IoU 기반 단일 대상 추적. 전문 다중 객체 추적기가 아님.
- 광학적 선형 후보(흰색/황색, 연속성)와 대상 중심 상대 위치 변화: 실험용. **차선 위반으로 확정하지 않음.** 곡선, 그림자, 옆 차선, 카메라 운동, 일시 가림에서 오탐 가능. 학습된 차선 세그멘테이션, 다중 객체 추적 및 법규 맥락은 후속 작업.
- 초당 최대 10 분석 요청; 실제 FPS 및 시간 측정. thermal status 0=none ~ 6=shutdown (Android 10+).
- 위치/GPS, 영상 녹화, 4K, 실제 신고, Gemma 3n, 공공데이터 파인튜닝은 미구현. 서버/인터넷 권한 없음. 기기 메모리만 사용. 화면 비활성화 시 종료.

## GitHub Actions
- Actions → Android PoC build → Run workflow (수동 실행, private repo Actions 할당량 확인 후 실행).
- 성공 시 Artifacts의 justice-android-poc-debug ZIP을 다운로드하고 APK를 설치한다.
- GitHub Actions 빌드 성공 여부는 별도 확인해야 한다.

## 실기기 검증 절차
1. 비행기 모드(카메라 권한 허용 후)에서 시작 가능 여부를 본다.
2. 정차 상태에서 합성 번호판으로 번호판 포맷 검증. 실제 번호판 수집 및 외부 공유는 피한다.
3. 합성/허가된 주행 영상을 화면에 재생하여 차량 및 선형 후보가 나타나는지 확인한다. 화면 재촬영은 실도로 검증을 대체하지 못한다.
4. 정차/안전한 주행 중 동승자가 10분/30분/60분 테스트 후 분석 FPS, 발열 상태, 메모리/종료 여부를 기록한다.
5. 후보 횟수는 실제 라벨과 별도로 비교한다. 후보와 실제 위반이 일치한다는 전제가 없다.
6. 정식 검증에서는 동영상 단위 train/test 분리, 정상 및 악조건 영상, 판독 불가율/전체 번호판 완전일치율, 이벤트 precision/recall을 측정한다.

### 기록 형식
기기명, OS, 해상도, 지속 시간, FPS, 평균/최대 ms, thermal 상태, OCR 대상 수, 형식 일치 수, 전체 문자열 수동 확인 결과(번호판 문자열은 기록하지 않음), 실제/오탐/누락 이벤트 수.

### 데이터 및 참고
- EfficientDet-Lite0 INT8: https://storage.googleapis.com/mediapipe-models/object_detector/efficientdet_lite0/int8/1/efficientdet_lite0.tflite
- MediaPipe Object Detector: https://developers.google.com/edge/mediapipe/solutions/vision/object_detector
- 모델 및 의존성의 재배포 조건은 공개 출시 전 다시 검토.
- ML Kit Korean OCR: https://developers.google.com/ml-kit/vision/text-recognition/v2/android
- AI-Hub 71555 교통법규 위반, 197 차선, 172 OCR (다운로드·학습 미진행). 데이터 원본을 프로젝트에 포함하지 않는다.
