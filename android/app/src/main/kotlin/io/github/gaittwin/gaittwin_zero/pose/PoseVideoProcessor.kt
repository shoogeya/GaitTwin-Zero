package io.github.gaittwin.gaittwin_zero.pose

import android.content.Context
import android.os.SystemClock
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.core.Delegate
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.poselandmarker.PoseLandmarker
import java.security.MessageDigest
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.max
import kotlin.math.min

/** Number of landmarks in the MediaPipe BlazePose topology. */
const val NUM_LANDMARKS = 33

/** Values stored per landmark: x, y, z, visibility, presence. */
const val LANDMARK_STRIDE = 5

const val MEDIAPIPE_RUNTIME = "mediapipe-tasks-vision 1.4.0 (android, CPU)"

data class PoseOptions(
    val modelAsset: String,
    val targetFps: Double,
    val minDetectionConfidence: Float,
    val minPresenceConfidence: Float,
    val minTrackingConfidence: Float,
)

class CancelledException : Exception("Processing was cancelled")

/**
 * Runs MediaPipe Pose Landmarker in VIDEO mode over a local video file.
 * Everything happens on the device; nothing is transmitted.
 */
class PoseVideoProcessor(private val context: Context) {

    fun process(
        path: String,
        opts: PoseOptions,
        cancelled: AtomicBoolean,
        onProgress: (done: Int, total: Int) -> Unit,
    ): Map<String, Any?> {
        val started = SystemClock.elapsedRealtime()
        VideoFrameSource(path).use { src ->
            val info = src.info
            val stride = src.strideFor(opts.targetFps)
            val indices = (0 until info.frameCount step stride).toList()
            val n = indices.size

            val timestampsMs = LongArray(n)
            val landmarks = FloatArray(n * NUM_LANDMARKS * LANDMARK_STRIDE) { Float.NaN }
            val detected = ByteArray(n)
            val luma = FloatArray(n) { Float.NaN }
            val motion = FloatArray(n) { Float.NaN }
            val firstPts = info.ptsUs?.first() ?: 0L

            var decodeMs = 0L
            var inferenceMs = 0L
            var lastTs = -1L
            var analysedWidth = 0
            var analysedHeight = 0
            val stats = FrameStatistics()

            createLandmarker(opts).use { landmarker ->
                var out = 0
                val batch = 4 * stride
                var start = 0
                while (start < info.frameCount) {
                    if (cancelled.get()) throw CancelledException()
                    val count = min(batch, info.frameCount - start)
                    val t0 = SystemClock.elapsedRealtime()
                    var tDecodeEnd = t0
                    src.decodeBatch(start, count) { idx, frame ->
                        if (idx % stride != 0 || out >= n) return@decodeBatch
                        if (tDecodeEnd == t0) tDecodeEnd = SystemClock.elapsedRealtime()
                        analysedWidth = frame.width
                        analysedHeight = frame.height

                        // Real container timestamp when available (handles variable
                        // frame rate), otherwise the nominal frame time.
                        var ts = info.ptsUs?.let { (it[idx] - firstPts) / 1000L }
                            ?: (idx * 1000.0 / info.sourceFps).toLong()
                        if (ts <= lastTs) ts = lastTs + 1 // detectForVideo needs strictly increasing times
                        lastTs = ts
                        timestampsMs[out] = ts

                        val ti = SystemClock.elapsedRealtime()
                        val result = landmarker.detectForVideo(BitmapImageBuilder(frame).build(), ts)
                        inferenceMs += SystemClock.elapsedRealtime() - ti

                        var box: FloatArray? = null
                        val pose = result.landmarks().firstOrNull()
                        if (pose != null && pose.size == NUM_LANDMARKS) {
                            detected[out] = 1
                            var x0 = 1f; var y0 = 1f; var x1 = 0f; var y1 = 0f
                            for ((j, lm) in pose.withIndex()) {
                                val o = (out * NUM_LANDMARKS + j) * LANDMARK_STRIDE
                                landmarks[o] = lm.x()
                                landmarks[o + 1] = lm.y()
                                landmarks[o + 2] = lm.z()
                                landmarks[o + 3] = lm.visibility().orElse(Float.NaN)
                                landmarks[o + 4] = lm.presence().orElse(Float.NaN)
                                x0 = min(x0, lm.x()); y0 = min(y0, lm.y())
                                x1 = max(x1, lm.x()); y1 = max(y1, lm.y())
                            }
                            box = floatArrayOf(x0, y0, x1, y1)
                        }
                        val s = stats.next(frame, box)
                        luma[out] = s.luma
                        motion[out] = s.backgroundMotion
                        out++
                        onProgress(out, n)
                    }
                    decodeMs += tDecodeEnd - t0
                    start += count
                }
                if (out != n) throw IllegalStateException("Decoded $out of $n expected frames")
            }

            return mapOf(
                "frameCount" to n,
                "timestampsMs" to timestampsMs,
                "landmarks" to landmarks,
                "detected" to detected,
                "luma" to luma,
                "backgroundMotion" to motion,
                "modelAsset" to opts.modelAsset,
                "modelSha256" to sha256OfAsset(opts.modelAsset),
                "runtime" to MEDIAPIPE_RUNTIME,
                "sourceFps" to info.sourceFps,
                "analysedFps" to info.sourceFps / stride,
                "frameStride" to stride,
                "sourceFrameCount" to info.frameCount,
                "durationMs" to info.durationMs,
                "width" to info.uprightWidth,
                "height" to info.uprightHeight,
                "analysedWidth" to analysedWidth,
                "analysedHeight" to analysedHeight,
                "rotationDegrees" to info.rotationDegrees,
                "timestampSource" to if (info.ptsUs != null) "container_pts" else "nominal_frame_rate",
                "decodeMs" to decodeMs,
                "inferenceMs" to inferenceMs,
                "totalMs" to (SystemClock.elapsedRealtime() - started),
            )
        }
    }

    private fun createLandmarker(opts: PoseOptions): PoseLandmarker {
        val base = BaseOptions.builder()
            .setModelAssetPath("models/${opts.modelAsset}")
            // CPU for deterministic, reproducible results across devices.
            .setDelegate(Delegate.CPU)
            .build()
        val options = PoseLandmarker.PoseLandmarkerOptions.builder()
            .setBaseOptions(base)
            .setRunningMode(RunningMode.VIDEO)
            .setNumPoses(1)
            .setMinPoseDetectionConfidence(opts.minDetectionConfidence)
            .setMinPosePresenceConfidence(opts.minPresenceConfidence)
            .setMinTrackingConfidence(opts.minTrackingConfidence)
            .setOutputSegmentationMasks(false)
            .build()
        return PoseLandmarker.createFromOptions(context, options)
    }

    private fun sha256OfAsset(name: String): String {
        val md = MessageDigest.getInstance("SHA-256")
        context.assets.open("models/$name").use { input ->
            val buf = ByteArray(1 shl 16)
            while (true) {
                val r = input.read(buf)
                if (r < 0) break
                md.update(buf, 0, r)
            }
        }
        return md.digest().joinToString("") { "%02x".format(it) }
    }
}
