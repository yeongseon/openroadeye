import AVFoundation
import UIKit

// Standalone AVFoundation rear-camera driver for the Dart `CameraGateway`
// contract. It does not import Flutter; a thin platform adapter maps:
//   isSupported()       -> OpenRoadEyeCaptureDriver.isSupported()
//   requestPermission() -> requestPermission(completion:)
//   start()             -> start(completion:)  (failure code -> CameraGatewayException)
//   stop()              -> stop()
//   pollDiagnostics()   -> pollDiagnostics().wireMap
//   buildPreview        -> makePreviewView()
// Frames never leave this file: only counters and dimensions are kept. No
// pixel copy, storage, network, audio or background capture.

struct CaptureDriverError: Error, Equatable {
    let code: String

    static let unsupported = CaptureDriverError(code: "unsupported")
    static let permissionDenied = CaptureDriverError(code: "permission_denied")
    static let cancelled = CaptureDriverError(code: "cancelled")
    static let notForeground = CaptureDriverError(code: "not_foreground")
    static let cameraUnavailable = CaptureDriverError(code: "camera_unavailable")
    static let configurationFailed = CaptureDriverError(code: "configuration_failed")
}

struct CaptureDiagnostics: Equatable {
    static let maxCount = Int(Int32.max)
    static let maxDimension = 16384

    var analyzedFrames = 0
    var width = 0
    var height = 0
    var previewStreaming = false

    /// Same keys the Dart `CameraDiagnostics.fromMap` reads.
    var wireMap: [String: Any] {
        [
            "analyzedFrames": analyzedFrames,
            "width": width,
            "height": height,
            "previewStreaming": previewStreaming,
        ]
    }
}

final class CapturePreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    private var previewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }

    var boundSession: AVCaptureSession? { previewLayer.session }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        isUserInteractionEnabled = false
        previewLayer.videoGravity = .resizeAspectFill
    }

    required init?(coder: NSCoder) {
        return nil
    }

    func bind(_ session: AVCaptureSession?) {
        previewLayer.session = session
        updateOrientation()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateOrientation()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateOrientation()
    }

    private func updateOrientation() {
        guard let connection = previewLayer.connection,
            let orientation = window?.windowScene?.interfaceOrientation
        else { return }
        if #available(iOS 17.0, *) {
            let angle: CGFloat
            switch orientation {
            case .landscapeRight: angle = 0
            case .portraitUpsideDown: angle = 270
            case .landscapeLeft: angle = 180
            default: angle = 90
            }
            if connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
            }
        } else if connection.isVideoOrientationSupported,
            let mapped = AVCaptureVideoOrientation(rawValue: orientation.rawValue)
        {
            connection.videoOrientation = mapped
        }
    }
}

final class OpenRoadEyeCaptureDriver {
    typealias StartCompletion = (Result<Void, CaptureDriverError>) -> Void

    private static let targetFramesPerSecond: Int32 = 30

    private final class Run {
        let id: UInt64
        let session: AVCaptureSession
        let output: AVCaptureVideoDataOutput
        let sink: FrameSink
        var observers: [NSObjectProtocol] = []

        init(id: UInt64, session: AVCaptureSession, output: AVCaptureVideoDataOutput, sink: FrameSink) {
            self.id = id
            self.session = session
            self.output = output
            self.sink = sink
        }
    }

    private final class FrameSink: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
        private let id: UInt64
        private weak var driver: OpenRoadEyeCaptureDriver?

        init(id: UInt64, driver: OpenRoadEyeCaptureDriver) {
            self.id = id
            self.driver = driver
        }

        func captureOutput(
            _ output: AVCaptureOutput,
            didOutput sampleBuffer: CMSampleBuffer,
            from connection: AVCaptureConnection
        ) {
            guard let image = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
            driver?.recordFrame(
                id: id,
                width: CVPixelBufferGetWidth(image),
                height: CVPixelBufferGetHeight(image))
        }
    }

    private let lock = NSLock()
    private let sessionQueue = DispatchQueue(label: "openroadeye.capture.session")
    private let frameQueue = DispatchQueue(label: "openroadeye.capture.frames")

    // Guarded by `lock`.
    private var generation: UInt64 = 0
    private var pending: (id: UInt64, completion: StartCompletion)?
    private var run: Run?
    private var diagnostics = CaptureDiagnostics()
    private var foreground = true

    // Main thread only.
    private let previews = NSHashTable<CapturePreviewView>.weakObjects()
    private var lifecycleObservers: [NSObjectProtocol] = []

    /// Create on the main thread.
    init() {
        foreground = UIApplication.shared.applicationState != .background
        let center = NotificationCenter.default
        lifecycleObservers = [
            center.addObserver(
                forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
            ) { [weak self] _ in
                self?.setForeground(false)
                self?.stop()
            },
            center.addObserver(
                forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main
            ) { [weak self] _ in
                self?.setForeground(true)
            },
        ]
    }

    deinit {
        lifecycleObservers.forEach { NotificationCenter.default.removeObserver($0) }
        stop()
    }

    // MARK: Contract surface

    static func isSupported() -> Bool {
        rearCamera() != nil
    }

    func requestPermission(completion: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            Self.deliver { completion(true) }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Self.deliver { completion(granted) }
            }
        default:
            Self.deliver { completion(false) }
        }
    }

    /// Completion runs once on the main queue. A newer `start` or any `stop`
    /// completes an unfinished start with `.cancelled` and the camera is never
    /// bound afterwards. Starting while already running succeeds immediately.
    func start(completion: @escaping StartCompletion) {
        enum Outcome {
            case alreadyRunning
            case begin(id: UInt64, superseded: StartCompletion?, previous: Run?)
        }
        let outcome: Outcome = locked {
            if run != nil && pending == nil { return .alreadyRunning }
            generation &+= 1
            let id = generation
            let superseded = pending?.completion
            pending = (id, completion)
            return .begin(id: id, superseded: superseded, previous: detachRunLocked())
        }
        switch outcome {
        case .alreadyRunning:
            Self.deliver { completion(.success(())) }
        case let .begin(id, superseded, previous):
            if let superseded { Self.deliver { superseded(.failure(.cancelled)) } }
            teardown(previous)
            sessionQueue.async { [weak self] in self?.begin(id: id) }
        }
    }

    /// Idempotent. `completion`, if given, runs on the main queue once the
    /// session, outputs, delegates and observers have been released.
    func stop(completion: (() -> Void)? = nil) {
        let (cancelled, previous): (StartCompletion?, Run?) = locked {
            generation &+= 1
            let cancelled = pending?.completion
            pending = nil
            return (cancelled, detachRunLocked())
        }
        if let cancelled { Self.deliver { cancelled(.failure(.cancelled)) } }
        teardown(previous, then: completion)
    }

    func pollDiagnostics() -> CaptureDiagnostics {
        locked { diagnostics }
    }

    /// Main thread only. Shows the live session while one exists.
    func makePreviewView() -> UIView {
        let view = CapturePreviewView(frame: .zero)
        previews.add(view)
        view.bind(locked { run?.session })
        return view
    }

    // MARK: Start sequence (sessionQueue)

    private func begin(id: UInt64) {
        guard isCurrent(id) else { return }
        guard locked({ foreground }) else { return fail(id: id, .notForeground) }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndRun(id: id)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                self?.sessionQueue.async {
                    if granted {
                        self?.configureAndRun(id: id)
                    } else {
                        self?.fail(id: id, .permissionDenied)
                    }
                }
            }
        default:
            fail(id: id, .permissionDenied)
        }
    }

    private func configureAndRun(id: UInt64) {
        guard isCurrent(id) else { return }
        guard let device = Self.rearCamera() else { return fail(id: id, .unsupported) }
        guard let input = try? AVCaptureDeviceInput(device: device) else {
            return fail(id: id, .cameraUnavailable)
        }

        let session = AVCaptureSession()
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        let sink = FrameSink(id: id, driver: self)

        session.beginConfiguration()
        session.sessionPreset = session.canSetSessionPreset(.hd1920x1080) ? .hd1920x1080 : .high
        guard session.canAddInput(input), session.canAddOutput(output) else {
            session.commitConfiguration()
            return fail(id: id, .configurationFailed)
        }
        session.addInput(input)
        session.addOutput(output)
        output.setSampleBufferDelegate(sink, queue: frameQueue)
        session.commitConfiguration()
        Self.applyFrameRate(device)

        let current = Run(id: id, session: session, output: output, sink: sink)
        let center = NotificationCenter.default
        current.observers = [
            center.addObserver(
                forName: .AVCaptureSessionWasInterrupted, object: session, queue: nil
            ) { [weak self] _ in self?.setStreaming(id: id, false) },
            center.addObserver(
                forName: .AVCaptureSessionInterruptionEnded, object: session, queue: nil
            ) { [weak self] _ in self?.setStreaming(id: id, session.isRunning) },
            center.addObserver(
                forName: .AVCaptureSessionRuntimeError, object: session, queue: nil
            ) { [weak self] _ in self?.runtimeFailed(id: id) },
        ]

        let bound: Bool = locked {
            guard generation == id, pending?.id == id else { return false }
            run = current
            return true
        }
        guard bound else {
            releaseAndUnbind(current)
            return
        }

        let previews = self.previews
        DispatchQueue.main.async { [weak self] in
            guard let self, self.locked({ self.run?.id == id }) else { return }
            previews.allObjects.forEach { $0.bind(session) }
        }

        session.startRunning()

        let completion: StartCompletion? = locked {
            guard run?.id == id, pending?.id == id else { return nil }
            guard session.isRunning else { return nil }
            diagnostics.previewStreaming = true
            return takePendingLocked(id: id)
        }
        if let completion {
            Self.deliver { completion(.success(())) }
        } else if isCurrent(id) {
            fail(id: id, .cameraUnavailable)
        }
    }

    // MARK: State

    private func recordFrame(id: UInt64, width: Int, height: Int) {
        lock.lock()
        defer { lock.unlock() }
        guard run?.id == id else { return }
        diagnostics.analyzedFrames = min(diagnostics.analyzedFrames + 1, CaptureDiagnostics.maxCount)
        diagnostics.width = min(max(width, 0), CaptureDiagnostics.maxDimension)
        diagnostics.height = min(max(height, 0), CaptureDiagnostics.maxDimension)
    }

    private func setStreaming(id: UInt64, _ streaming: Bool) {
        locked {
            guard run?.id == id else { return }
            diagnostics.previewStreaming = streaming
        }
    }

    private func setForeground(_ value: Bool) {
        locked { foreground = value }
    }

    private func runtimeFailed(id: UInt64) {
        let previous: Run? = locked { run?.id == id ? detachRunLocked() : nil }
        teardown(previous)
    }

    private func isCurrent(_ id: UInt64) -> Bool {
        locked { generation == id }
    }

    private func fail(id: UInt64, _ error: CaptureDriverError) {
        let (completion, previous): (StartCompletion?, Run?) = locked {
            (takePendingLocked(id: id), run?.id == id ? detachRunLocked() : nil)
        }
        teardown(previous)
        if let completion { Self.deliver { completion(.failure(error)) } }
    }

    private func takePendingLocked(id: UInt64) -> StartCompletion? {
        guard let current = pending, current.id == id else { return nil }
        pending = nil
        return current.completion
    }

    private func detachRunLocked() -> Run? {
        let previous = run
        run = nil
        diagnostics = CaptureDiagnostics()
        return previous
    }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    // MARK: Cleanup

    private func teardown(_ run: Run?, then completion: (() -> Void)? = nil) {
        let previews = self.previews
        sessionQueue.async {
            if let run {
                Self.release(run)
                DispatchQueue.main.async {
                    for view in previews.allObjects where view.boundSession === run.session {
                        view.bind(nil)
                    }
                }
            }
            if let completion { Self.deliver(completion) }
        }
    }

    private func releaseAndUnbind(_ run: Run) {
        Self.release(run)
        let previews = self.previews
        DispatchQueue.main.async {
            for view in previews.allObjects where view.boundSession === run.session {
                view.bind(nil)
            }
        }
    }

    private static func release(_ run: Run) {
        run.observers.forEach { NotificationCenter.default.removeObserver($0) }
        run.observers.removeAll()
        run.output.setSampleBufferDelegate(nil, queue: nil)
        run.session.stopRunning()
        run.session.beginConfiguration()
        run.session.inputs.forEach(run.session.removeInput)
        run.session.outputs.forEach(run.session.removeOutput)
        run.session.commitConfiguration()
    }

    // MARK: Helpers

    private static func rearCamera() -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
    }

    private static func applyFrameRate(_ device: AVCaptureDevice) {
        let fps = Double(targetFramesPerSecond)
        guard
            device.activeFormat.videoSupportedFrameRateRanges.contains(where: {
                $0.minFrameRate <= fps && fps <= $0.maxFrameRate
            }),
            (try? device.lockForConfiguration()) != nil
        else { return }
        let duration = CMTime(value: 1, timescale: targetFramesPerSecond)
        device.activeVideoMinFrameDuration = duration
        device.activeVideoMaxFrameDuration = duration
        device.unlockForConfiguration()
    }

    private static func deliver(_ body: @escaping () -> Void) {
        DispatchQueue.main.async(execute: body)
    }
}
