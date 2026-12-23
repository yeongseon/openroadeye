import Flutter
import UIKit

/// Bridges the Dart `CameraGateway` contract to `OpenRoadEyeCaptureDriver`.
///
/// MethodChannel `openroadeye/camera` (same protocol as Android):
///   isSupported       -> Bool (false when no rear camera exists, e.g. the simulator)
///   requestPermission -> "granted" | "denied"
///   start             -> nil, or FlutterError(code) with the driver's failure code
///   stop              -> nil, once the session has been released
///   diagnostics       -> {analyzedFrames, width, height, previewStreaming}
/// Platform view `openroadeye/camera_preview`: a native AVCaptureVideoPreviewLayer view.
/// Frames never reach Flutter. No audio, storage, network or background capture.
final class OpenRoadEyeCameraPlugin: NSObject, FlutterPlugin {
    static let channelName = "openroadeye/camera"
    static let viewType = "openroadeye/camera_preview"

    private let driver: OpenRoadEyeCaptureDriver

    init(driver: OpenRoadEyeCaptureDriver) {
        self.driver = driver
        super.init()
    }

    static func register(with registrar: FlutterPluginRegistrar) {
        let driver = OpenRoadEyeCaptureDriver()
        let plugin = OpenRoadEyeCameraPlugin(driver: driver)
        let channel = FlutterMethodChannel(
            name: channelName, binaryMessenger: registrar.messenger())
        registrar.addMethodCallDelegate(plugin, channel: channel)
        registrar.register(PreviewFactory(driver: driver), withId: viewType)
        registrar.publish(plugin)
    }

    func detachFromEngine(for registrar: FlutterPluginRegistrar) {
        driver.stop()
    }

    func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "isSupported":
            result(OpenRoadEyeCaptureDriver.isSupported())
        case "requestPermission":
            driver.requestPermission { granted in result(granted ? "granted" : "denied") }
        case "start":
            driver.start { outcome in
                switch outcome {
                case .success:
                    result(nil)
                case .failure(let error):
                    result(FlutterError(code: error.code, message: nil, details: nil))
                }
            }
        case "stop":
            driver.stop { result(nil) }
        case "diagnostics":
            result(driver.pollDiagnostics().wireMap)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    private final class PreviewFactory: NSObject, FlutterPlatformViewFactory {
        private let driver: OpenRoadEyeCaptureDriver

        init(driver: OpenRoadEyeCaptureDriver) {
            self.driver = driver
            super.init()
        }

        func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
            FlutterStandardMessageCodec.sharedInstance()
        }

        func create(
            withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?
        ) -> FlutterPlatformView {
            PreviewPlatformView(view: driver.makePreviewView())
        }
    }

    private final class PreviewPlatformView: NSObject, FlutterPlatformView {
        private let preview: UIView

        init(view: UIView) {
            preview = view
            super.init()
        }

        func view() -> UIView { preview }
    }
}
