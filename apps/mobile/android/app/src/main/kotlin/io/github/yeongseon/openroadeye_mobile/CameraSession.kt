package io.github.yeongseon.openroadeye_mobile

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.os.Looper
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleOwner
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicLong

/**
 * Owns the single CameraX session: rear-camera preview into a native
 * [PreviewView] plus a counting-only [ImageAnalysis].
 *
 * Rules (all state below except the counters is touched on the main thread):
 *  - Frames never leave native code. The analyzer only counts and reads the
 *    buffer size; it copies nothing and always closes the [androidx.camera.core.ImageProxy].
 *  - Analysis uses STRATEGY_KEEP_ONLY_LATEST (queue of one). CameraX has no
 *    public dropped/received counter, so none is reported (see [AnalyzerStats]).
 *  - [generation] advances on every start/stop/detach/shutdown. A start whose
 *    callback arrives for an older generation returns without binding, so a
 *    cancelled or disposed session can never be resurrected.
 *  - Every start callback is answered exactly once (success, failure or cancel).
 *  - No audio, storage, network or recording.
 */
class CameraSession(private val context: Context) {

    private class PendingStart(val generation: Long, val done: (String?) -> Unit)

    private var activity: Activity? = null
    private var previewView: PreviewView? = null
    private var provider: ProcessCameraProvider? = null
    private var preview: Preview? = null
    private var analysis: ImageAnalysis? = null
    private var analysisExecutor: ExecutorService? = null
    private var pending: PendingStart? = null
    private var permissionCallback: ((Boolean) -> Unit)? = null
    private var closed = false

    @Volatile private var generation = 0L
    @Volatile private var streaming = false
    @Volatile private var width = 0
    @Volatile private var height = 0
    private val analyzed = AtomicLong(0)
    private val stats = AnalyzerStats()

    // ---- attachment -------------------------------------------------------

    fun attachActivity(activity: Activity) {
        this.activity = activity
    }

    fun detachActivity() {
        stop()
        // Resolve a prompt that can no longer be answered through this activity.
        val callback = permissionCallback
        permissionCallback = null
        callback?.invoke(false)
        activity = null
    }

    fun attachPreview(view: PreviewView) {
        previewView = view
        // A start may be waiting for the view to be created.
        tryBind(generation)
    }

    /**
     * Only the currently attached view matters; a late dispose of an older view
     * is ignored. A pending (newer) start is never cancelled here: it keeps
     * waiting for a fresh view. A camera already bound to this view is released.
     */
    fun detachPreview(view: PreviewView) {
        if (previewView !== view) return
        previewView = null
        if (streaming) releaseCamera()
    }

    /** Terminal: releases everything; later calls fail with "closed". */
    fun shutdown() {
        stop()
        closed = true
        permissionCallback?.invoke(false)
        permissionCallback = null
        activity = null
        previewView = null
    }

    // ---- permission -------------------------------------------------------

    private fun hasPermission(): Boolean =
        ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) ==
            PackageManager.PERMISSION_GRANTED

    fun requestPermission(done: (Boolean) -> Unit) {
        requireMain()
        if (hasPermission()) {
            done(true)
            return
        }
        val host = activity
        if (host == null || closed) {
            done(false)
            return
        }
        permissionCallback?.invoke(false) // superseded request
        permissionCallback = done
        ActivityCompat.requestPermissions(host, arrayOf(Manifest.permission.CAMERA), PERMISSION_REQUEST)
    }

    /** Returns true when the result belonged to this session. */
    fun onPermissionResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != PERMISSION_REQUEST) return false
        val callback = permissionCallback
        permissionCallback = null
        callback?.invoke(grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED)
        return true
    }

    // ---- start / stop -----------------------------------------------------

    /** [done] receives null on success or an error code. */
    fun start(done: (String?) -> Unit) {
        requireMain()
        if (closed) {
            done("closed")
            return
        }
        if (!hasPermission()) {
            done("permission_denied")
            return
        }
        if (activity !is LifecycleOwner) {
            done("unsupported")
            return
        }
        cancelPending()
        releaseCamera()
        val gen = ++generation
        analyzed.set(0)
        stats.reset()
        width = 0
        height = 0
        pending = PendingStart(gen, done)

        val future = ProcessCameraProvider.getInstance(context)
        future.addListener(
            {
                // Stale callback: stopped, restarted, detached or shut down meanwhile.
                if (gen != generation || pending?.generation != gen) return@addListener
                try {
                    provider = future.get()
                } catch (e: Exception) {
                    finishPending(gen, "camera_unavailable")
                    return@addListener
                }
                tryBind(gen)
            },
            ContextCompat.getMainExecutor(context),
        )
    }

    /** Idempotent. Cancels a pending start and releases the camera. */
    fun stop() {
        requireMain()
        generation++
        cancelPending()
        releaseCamera()
        // Dart removes the preview on Stop; a later start waits for a new view.
        // (start must not clear it: the view may legitimately arrive first.)
        previewView = null
    }

    private fun tryBind(gen: Long) {
        val request = pending ?: return
        if (request.generation != gen || gen != generation || closed) return
        val cameraProvider = provider ?: return
        val owner = activity as? LifecycleOwner ?: return
        val view = previewView ?: return // wait for the platform view

        val executor = Executors.newSingleThreadExecutor()
        val previewCase = Preview.Builder().build()
        val analysisCase = ImageAnalysis.Builder()
            .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
            .build()
        analysisCase.setAnalyzer(executor) { image ->
            val startedAt = System.nanoTime()
            try {
                // Counting only: no pixel access, no copy.
                if (gen == generation) {
                    width = image.width
                    height = image.height
                    analyzed.incrementAndGet()
                }
            } finally {
                image.close()
                // Callback body only; explicitly not end-to-end or model latency.
                if (gen == generation) stats.record(startedAt, System.nanoTime() - startedAt)
            }
        }
        try {
            previewCase.setSurfaceProvider(view.surfaceProvider)
            cameraProvider.bindToLifecycle(owner, CameraSelector.DEFAULT_BACK_CAMERA, previewCase, analysisCase)
        } catch (e: Exception) {
            analysisCase.clearAnalyzer()
            executor.shutdown()
            finishPending(gen, "camera_unavailable")
            return
        }
        preview = previewCase
        analysis = analysisCase
        analysisExecutor = executor
        streaming = true
        finishPending(gen, null)
    }

    private fun finishPending(gen: Long, error: String?) {
        val request = pending
        if (request != null && request.generation == gen) {
            pending = null
            request.done(error)
        }
    }

    private fun cancelPending() {
        val request = pending ?: return
        pending = null
        request.done("cancelled")
    }

    private fun releaseCamera() {
        streaming = false
        analysis?.clearAnalyzer()
        try {
            val cameraProvider = provider
            val previewCase = preview
            val analysisCase = analysis
            if (cameraProvider != null && previewCase != null && analysisCase != null) {
                cameraProvider.unbind(previewCase, analysisCase)
            }
        } catch (e: Exception) {
            // Releasing must never throw into the caller.
        }
        analysisExecutor?.shutdown()
        analysisExecutor = null
        preview = null
        analysis = null
    }

    // ---- diagnostics ------------------------------------------------------

    /** Small counters only. */
    fun diagnostics(): Map<String, Any> {
        val out = HashMap<String, Any>(stats.snapshot())
        out["analyzedFrames"] = analyzed.get().coerceAtMost(Int.MAX_VALUE.toLong()).toInt()
        out["width"] = width
        out["height"] = height
        out["previewStreaming"] = streaming
        return out
    }

    private fun requireMain() {
        check(Looper.myLooper() == Looper.getMainLooper()) { "main thread only" }
    }

    companion object {
        private const val PERMISSION_REQUEST = 0x0E11
    }
}
