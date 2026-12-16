package io.github.gaittwin.gaittwin_zero.pose

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Flutter bridge for on-device pose estimation.
 *
 * Method channel `gaittwin/pose`:
 *   - `processVideo` {path, modelAsset, targetFps, minDetectionConfidence,
 *     minPresenceConfidence, minTrackingConfidence} → result map
 *   - `cancel` → requests cancellation of the running job
 * Event channel `gaittwin/pose_progress`: {done, total}
 */
private const val TAG = "GaitTwinPose"

class PoseChannel(context: Context, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val appContext = context.applicationContext
    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val cancelled = AtomicBoolean(false)
    private val running = AtomicBoolean(false)
    private var progressSink: EventChannel.EventSink? = null
    private var lastProgressAt = 0L

    init {
        MethodChannel(messenger, "gaittwin/pose").setMethodCallHandler(this)
        EventChannel(messenger, "gaittwin/pose_progress").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) { progressSink = events }
            override fun onCancel(arguments: Any?) { progressSink = null }
        })
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "processVideo" -> start(call, result)
            "cancel" -> { cancelled.set(true); result.success(null) }
            else -> result.notImplemented()
        }
    }

    private fun start(call: MethodCall, result: MethodChannel.Result) {
        if (!running.compareAndSet(false, true)) {
            result.error("BUSY", "Another video is already being processed.", null)
            return
        }
        cancelled.set(false)
        val opts = try {
            PoseOptions(
                modelAsset = call.argument<String>("modelAsset")!!,
                targetFps = call.argument<Double>("targetFps")!!,
                minDetectionConfidence = call.argument<Double>("minDetectionConfidence")!!.toFloat(),
                minPresenceConfidence = call.argument<Double>("minPresenceConfidence")!!.toFloat(),
                minTrackingConfidence = call.argument<Double>("minTrackingConfidence")!!.toFloat(),
            )
        } catch (e: Exception) {
            running.set(false)
            result.error("BAD_ARGS", "Invalid processing options: ${e.message}", null)
            return
        }
        val path = call.argument<String>("path")
        if (path == null) {
            running.set(false)
            result.error("BAD_ARGS", "Missing video path.", null)
            return
        }

        executor.execute {
            try {
                val out = PoseVideoProcessor(appContext).process(path, opts, cancelled) { done, total ->
                    // Throttle progress events to ~10 per second.
                    val now = SystemClock.elapsedRealtime()
                    if (done == total || now - lastProgressAt > 100) {
                        lastProgressAt = now
                        main.post { progressSink?.success(mapOf("done" to done, "total" to total)) }
                    }
                }
                main.post { result.success(out) }
            } catch (e: CancelledException) {
                main.post { result.error("CANCELLED", "Processing was cancelled.", null) }
            } catch (e: UnsupportedVideoException) {
                main.post { result.error("UNSUPPORTED_VIDEO", e.message, null) }
            } catch (e: OutOfMemoryError) {
                main.post { result.error("OUT_OF_MEMORY", "The phone ran out of memory while decoding the video.", null) }
            } catch (e: Throwable) {
                Log.e(TAG, "Pose processing failed", e)
                main.post { result.error("PROCESSING_FAILED", "${e.javaClass.simpleName}: ${e.message}", null) }
            } finally {
                running.set(false)
            }
        }
    }
}
