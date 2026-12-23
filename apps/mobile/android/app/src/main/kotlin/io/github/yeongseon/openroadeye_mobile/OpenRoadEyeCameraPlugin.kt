package io.github.yeongseon.openroadeye_mobile

import android.content.Context
import androidx.camera.view.PreviewView
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

/**
 * Bridges the Dart `CameraGateway` contract to [CameraSession].
 * Channel `openroadeye/camera`: requestPermission, start, stop, diagnostics.
 * Platform view `openroadeye/camera_preview`: native CameraX [PreviewView].
 */
class OpenRoadEyeCameraPlugin : FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler {

    private var session: CameraSession? = null
    private var channel: MethodChannel? = null
    private var binding: ActivityPluginBinding? = null

    private val permissionListener =
        io.flutter.plugin.common.PluginRegistry.RequestPermissionsResultListener { code, _, results ->
            session?.onPermissionResult(code, results) ?: false
        }

    override fun onAttachedToEngine(flutterBinding: FlutterPlugin.FlutterPluginBinding) {
        val created = CameraSession(flutterBinding.applicationContext)
        session = created
        channel = MethodChannel(flutterBinding.binaryMessenger, CHANNEL).also {
            it.setMethodCallHandler(this)
        }
        flutterBinding.platformViewRegistry.registerViewFactory(VIEW_TYPE, PreviewFactory(created))
    }

    override fun onDetachedFromEngine(flutterBinding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        session?.shutdown()
        session = null
    }

    override fun onAttachedToActivity(activityBinding: ActivityPluginBinding) {
        binding = activityBinding
        activityBinding.addRequestPermissionsResultListener(permissionListener)
        session?.attachActivity(activityBinding.activity)
    }

    override fun onDetachedFromActivityForConfigChanges() = releaseActivity()

    override fun onReattachedToActivityForConfigChanges(activityBinding: ActivityPluginBinding) =
        onAttachedToActivity(activityBinding)

    override fun onDetachedFromActivity() = releaseActivity()

    private fun releaseActivity() {
        binding?.removeRequestPermissionsResultListener(permissionListener)
        binding = null
        session?.detachActivity()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val current = session
        if (current == null) {
            result.error("closed", null, null)
            return
        }
        when (call.method) {
            "requestPermission" ->
                current.requestPermission { granted -> result.success(if (granted) "granted" else "denied") }
            "start" ->
                current.start { error ->
                    if (error == null) result.success(null) else result.error(error, null, null)
                }
            "stop" -> {
                current.stop()
                result.success(null)
            }
            "diagnostics" -> result.success(current.diagnostics())
            else -> result.notImplemented()
        }
    }

    private class PreviewFactory(private val session: CameraSession) :
        PlatformViewFactory(StandardMessageCodec.INSTANCE) {
        override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
            val view = PreviewView(context).apply {
                // TextureView-backed: composes reliably inside Flutter. Rear camera preview only.
                implementationMode = PreviewView.ImplementationMode.COMPATIBLE
                scaleType = PreviewView.ScaleType.FIT_CENTER
            }
            session.attachPreview(view)
            return object : PlatformView {
                override fun getView() = view
                override fun dispose() = session.detachPreview(view)
            }
        }
    }

    companion object {
        const val CHANNEL = "openroadeye/camera"
        const val VIEW_TYPE = "openroadeye/camera_preview"
    }
}
