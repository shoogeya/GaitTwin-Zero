package io.github.gaittwin.gaittwin_zero.pose

import android.graphics.Bitmap
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Cheap per-frame image statistics used for data-quality heuristics.
 *
 * - Mean luma (Rec. 601, 0..1) for the lighting warning.
 * - Background motion: mean absolute grey-level difference between
 *   consecutive analysed frames, computed only over pixels outside the
 *   person's (expanded) bounding box. With a fixed camera the background
 *   should barely change, so a high value suggests camera movement. This is a
 *   heuristic: moving background objects, lighting flicker or compression
 *   noise also raise it.
 */
class FrameStatistics(private val gridWidth: Int = 96) {
    private var prevGrey: FloatArray? = null
    private var prevBox: FloatArray? = null
    private var gridHeight = 0

    data class Stats(val luma: Float, val backgroundMotion: Float)

    /**
     * @param box normalised person bounding box [x0, y0, x1, y1] or null if no
     *   person was detected.
     */
    fun next(frame: Bitmap, box: FloatArray?): Stats {
        val gh = max(1, (gridWidth.toFloat() * frame.height / frame.width).toInt())
        val small = Bitmap.createScaledBitmap(frame, gridWidth, gh, true)
        val px = IntArray(gridWidth * gh)
        small.getPixels(px, 0, gridWidth, 0, 0, gridWidth, gh)
        if (small !== frame) small.recycle()

        val grey = FloatArray(px.size)
        var sum = 0.0
        for (i in px.indices) {
            val c = px[i]
            val y = (0.299f * ((c shr 16) and 0xFF) + 0.587f * ((c shr 8) and 0xFF) + 0.114f * (c and 0xFF)) / 255f
            grey[i] = y
            sum += y
        }
        val luma = (sum / px.size).toFloat()

        var motion = Float.NaN
        val prev = prevGrey
        if (prev != null && gh == gridHeight) {
            val a = box?.let { expand(it) }
            val b = prevBox?.let { expand(it) }
            var diff = 0.0
            var n = 0
            for (yy in 0 until gh) {
                val ny = (yy + 0.5f) / gh
                for (xx in 0 until gridWidth) {
                    val nx = (xx + 0.5f) / gridWidth
                    if (inside(a, nx, ny) || inside(b, nx, ny)) continue
                    val i = yy * gridWidth + xx
                    diff += abs(grey[i] - prev[i])
                    n++
                }
            }
            // Require at least 20% of the frame as background for a meaningful value.
            if (n >= px.size / 5) motion = (diff / n).toFloat()
        }
        prevGrey = grey
        prevBox = box
        gridHeight = gh
        return Stats(luma, motion)
    }

    private fun expand(b: FloatArray, margin: Float = 0.15f): FloatArray {
        val w = b[2] - b[0]
        val h = b[3] - b[1]
        return floatArrayOf(
            max(0f, b[0] - margin * w), max(0f, b[1] - margin * h),
            min(1f, b[2] + margin * w), min(1f, b[3] + margin * h),
        )
    }

    private fun inside(b: FloatArray?, x: Float, y: Float) =
        b != null && x >= b[0] && x <= b[2] && y >= b[1] && y <= b[3]
}
