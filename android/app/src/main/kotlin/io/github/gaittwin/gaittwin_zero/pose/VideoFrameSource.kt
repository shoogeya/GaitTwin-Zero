package io.github.gaittwin.gaittwin_zero.pose

import android.graphics.Bitmap
import android.graphics.Matrix
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import kotlin.math.max
import kotlin.math.roundToInt

/** Metadata of a local video file, read without any network access. */
data class VideoInfo(
    val frameCount: Int,
    val durationMs: Long,
    /** Raw (encoded) frame size before rotation. */
    val encodedWidth: Int,
    val encodedHeight: Int,
    val rotationDegrees: Int,
    /** Presentation timestamps in microseconds, display order, or null if unavailable. */
    val ptsUs: LongArray?,
    val sourceFps: Double,
) {
    val uprightWidth get() = if (rotationDegrees % 180 == 0) encodedWidth else encodedHeight
    val uprightHeight get() = if (rotationDegrees % 180 == 0) encodedHeight else encodedWidth
}

class UnsupportedVideoException(message: String) : Exception(message)

/**
 * Decodes frames from a local video file with [MediaMetadataRetriever]
 * (API 28+ batch frame access). Frames are returned upright and downscaled so
 * that the long side is at most [maxLongSide] pixels.
 */
class VideoFrameSource(private val path: String, private val maxLongSide: Int = 960) : AutoCloseable {
    private val retriever = MediaMetadataRetriever()
    val info: VideoInfo

    init {
        try {
            retriever.setDataSource(path)
        } catch (e: Exception) {
            retriever.release()
            throw UnsupportedVideoException("The video could not be opened: ${e.message}")
        }
        info = readInfo()
    }

    private fun meta(key: Int): String? = retriever.extractMetadata(key)

    private fun readInfo(): VideoInfo {
        if (meta(MediaMetadataRetriever.METADATA_KEY_HAS_VIDEO) != "yes") {
            throw UnsupportedVideoException("The file does not contain a video track.")
        }
        val frameCount = meta(MediaMetadataRetriever.METADATA_KEY_VIDEO_FRAME_COUNT)?.toIntOrNull()
            ?: throw UnsupportedVideoException("The video's frame count could not be read.")
        if (frameCount < 2) throw UnsupportedVideoException("The video has fewer than 2 frames.")
        val durationMs = meta(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
        val w = meta(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull() ?: 0
        val h = meta(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull() ?: 0
        val rot = meta(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
        if (w <= 0 || h <= 0) throw UnsupportedVideoException("The video's frame size could not be read.")

        val pts = readPresentationTimestamps()?.takeIf { it.size == frameCount }
        val fps = if (pts != null && pts.last() > pts.first()) {
            (pts.size - 1) * 1_000_000.0 / (pts.last() - pts.first())
        } else if (durationMs > 0) {
            frameCount * 1000.0 / durationMs
        } else {
            throw UnsupportedVideoException("Neither frame timestamps nor duration are available.")
        }
        return VideoInfo(frameCount, durationMs, w, h, rot, pts, fps)
    }

    /**
     * Reads every video sample's presentation time from the container so that
     * variable-frame-rate phone recordings are timed correctly. Returns times
     * sorted into display order, or null if the container cannot be parsed.
     */
    private fun readPresentationTimestamps(): LongArray? {
        val ex = MediaExtractor()
        return try {
            ex.setDataSource(path)
            val track = (0 until ex.trackCount).firstOrNull {
                ex.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("video/") == true
            } ?: return null
            ex.selectTrack(track)
            val out = ArrayList<Long>(1024)
            while (true) {
                val t = ex.sampleTime
                if (t < 0) break
                out.add(t)
                if (!ex.advance()) break
            }
            out.sort()
            out.toLongArray()
        } catch (e: Exception) {
            null
        } finally {
            ex.release()
        }
    }

    /**
     * Decodes frames [start, start+count) in display order and passes each
     * upright, downscaled bitmap to [consumer]. Bitmaps are recycled after the
     * consumer returns.
     */
    fun decodeBatch(start: Int, count: Int, consumer: (index: Int, frame: Bitmap) -> Unit) {
        val params = MediaMetadataRetriever.BitmapParams().apply {
            preferredConfig = Bitmap.Config.ARGB_8888
        }
        val frames = retriever.getFramesAtIndex(start, count, params)
        for ((k, raw) in frames.withIndex()) {
            val upright = toUprightScaled(raw)
            try {
                consumer(start + k, upright)
            } finally {
                if (upright !== raw) upright.recycle()
                raw.recycle()
            }
        }
    }

    private fun toUprightScaled(raw: Bitmap): Bitmap {
        // Some decoders already apply the rotation metadata, others do not.
        // Rotate only if the bitmap still has the encoded (unrotated) shape.
        val needsRotation = info.rotationDegrees % 360 != 0 &&
            raw.width == info.encodedWidth && raw.height == info.encodedHeight &&
            info.encodedWidth != info.encodedHeight
        val longSide = max(raw.width, raw.height)
        val scale = if (longSide > maxLongSide) maxLongSide.toFloat() / longSide else 1f
        if (!needsRotation && scale == 1f) return raw
        val m = Matrix().apply {
            if (needsRotation) postRotate(info.rotationDegrees.toFloat())
            if (scale != 1f) postScale(scale, scale)
        }
        return Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, m, true)
    }

    /** Frame index stride that brings the analysis rate to at most [targetFps]. */
    fun strideFor(targetFps: Double): Int = max(1, (info.sourceFps / targetFps).roundToInt())

    override fun close() = retriever.release()
}
