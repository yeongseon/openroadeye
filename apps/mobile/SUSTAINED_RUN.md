# Android sustained-run procedure (10 / 30 minutes)

**Status: prepared, not run.** No physical device run has been performed, so no result here is a measurement. The in-app counters are from a counting-only analyzer: there is no model, OCR or detector in this build. Runs measure the camera pipeline and the app shell, not detection quality or real-world driving. Do not run this while driving; use a stationary, mounted device pointed at a safe, non-identifying scene (or a covered lens). Never save screenshots, recordings or `adb` captures of the preview.

Use a single debug APK (`app-debug.apk`, see README). Record only the device class and Android version, not owner or serial.

## What each number is, and where it comes from

| Measure | Source | Observable? |
| --- | --- | --- |
| Analyzed frames (exact) | `analyzedFrames`: count of analyzer callbacks since Start | Yes. Exact counter, resets on Start |
| Analysis FPS | `analysisFps`: `(n-1) / span` over the last 32 callbacks (monotonic clock) | Yes, windowed. Shown `n/a` until 2 samples. It is the rate CameraX hands frames to the analyzer, **not** a camera receive rate |
| Analyzer callback time | `callbackLast/Mean/MaxMs` and `callbackP50/P95Ms` over the same 32-callback window | Yes. Time inside the native callback body only. **Not** capture-to-result, **not** end-to-end, **not** model latency,; p50/p95 use nearest ranks in this window |
| Negotiated analysis size | `width`×`height` of the latest frame | Yes |
| Preview streaming | `previewStreaming` | Yes |
| Dropped frames (distinct count) | None | **No.** `STRATEGY_KEEP_ONLY_LATEST` drops silently; CameraX has no public drop counter. UI shows `dropped n/a` |
| Camera receive FPS / sensor FPS | None | **No** public CameraX counter. Do not infer it from analysis FPS |
| Capture-to-event, model/stage latency | None | **No.** No model exists in this build |
| Battery level and temperature | `adb shell dumpsys battery` | Yes (system, coarse) |
| Thermal status | `adb shell dumpsys thermalservice` | Yes where the device supports it; otherwise record "unavailable" |
| App memory | `adb shell dumpsys meminfo io.github.yeongseon.openroadeye_mobile` (TOTAL PSS) | Yes, sampled |
| Sustained rate vs 5 FPS target | Derived from `analyzedFrames` deltas between samples | Yes, but the analysis rate of a counting-only analyzer says nothing about future model cost |

## Procedure

Prerequisite: one adb-authorized device, battery above 80%, screen timeout long enough or `adb shell svc power stayon usb` (restore afterwards with `svc power stayon false`), airplane mode on.

```sh
PKG=io.github.yeongseon.openroadeye_mobile
adb install -r build/app/outputs/flutter-apk/app-debug.apk
adb shell pm grant $PKG android.permission.CAMERA
adb shell am start -n $PKG/.MainActivity
adb shell dumpsys battery reset >/dev/null   # ensure real battery data
```

1. Tap **Start**. Wait for `Running`. Note the negotiated `width×height` from the status line.
2. Warm-up: let it run 10 minutes unmeasured for a 30-minute run (skip for the 10-minute smoke run).
3. Start the measured window and sample once a minute with the loop below. It reads the on-screen text through the accessibility tree, so no preview pixels are captured. (Reading the Flutter text this way has **not been tested**; if the text is missing, read it from the screen by hand and write it down.)

```sh
for i in $(seq 0 30); do   # use seq 0 10 for the 10-minute run
  date +%s
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null && adb shell cat /sdcard/ui.xml | grep -o 'Frames [0-9]*[^"]*\|Analyzer [^"]*'
  adb shell dumpsys battery | grep -E 'level|temperature'
  adb shell dumpsys thermalservice | grep -i 'status'
  adb shell dumpsys meminfo $PKG | grep -E 'TOTAL PSS|TOTAL '
  sleep 60
done
adb shell rm /sdcard/ui.xml
```

4. Tap **Stop**; confirm `Ready`. Stop clears the counters.

## Computing and reporting

- Sustained analysis FPS = (frames at end − frames at start) / elapsed seconds, from two `Frames` samples. Compare with the windowed `Analyzer` value; a mismatch is expected only if the rate varied.
- Report minimum, median and maximum of the per-minute `Analyzer` FPS, and the callback `max` seen. Record callback p50/p95 as rolling-window observations. A run-wide latency percentile requires raw per-callback timing samples; this app does not export them.
- Report battery level/temperature delta and thermal status first/last, and memory first/last (trend only).
- Mark dropped frames, receive FPS, capture-to-event and model latency as **not observable**.
- Record the result honestly, including a failed or interrupted run (preview lost, session moved to error). A 30-minute result applies to that device class only and does not satisfy the model-stage criteria in `docs/VALIDATION_PLAN.md`.
