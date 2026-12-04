package com.vn.hifi

import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.roundToInt

class VideoThumbnailHelper {
    private val executor: ExecutorService = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    fun extractVideoThumbnail(
        path: String,
        maxSize: Int,
        quality: Int,
        result: MethodChannel.Result,
    ) {
        if (path.isBlank() || executor.isShutdown) {
            result.success(null)
            return
        }
        executor.execute {
            val bytes = decodeThumbnailBytes(path, maxSize, quality)
            mainHandler.post { result.success(bytes) }
        }
    }

    fun dispose() {
        executor.shutdownNow()
    }

    private fun decodeThumbnailBytes(path: String, maxSize: Int, quality: Int): ByteArray? {
        if (!File(path).exists()) return null
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(path)
            val rawFrame = retriever.getFrameAtTime(
                1_000_000L,
                MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
            ) ?: retriever.getFrameAtTime(0L) ?: return null
            compressFrame(rawFrame, maxSize, quality)
        } catch (_: Exception) {
            null
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
                // Ignore retriever release errors.
            }
        }
    }

    private fun compressFrame(rawFrame: Bitmap, maxSize: Int, quality: Int): ByteArray? {
        val scaled = scaleBitmap(rawFrame, maxSize)
        return try {
            val stream = ByteArrayOutputStream()
            val clampedQuality = quality.coerceIn(1, 100)
            scaled.compress(Bitmap.CompressFormat.JPEG, clampedQuality, stream)
            val bytes = stream.toByteArray()
            if (bytes.isEmpty()) null else bytes
        } finally {
            if (scaled !== rawFrame) {
                rawFrame.recycle()
            }
            scaled.recycle()
        }
    }

    private fun scaleBitmap(source: Bitmap, maxSize: Int): Bitmap {
        if (maxSize <= 0) return source
        val longestSide = max(source.width, source.height)
        if (longestSide <= maxSize) return source
        val scale = maxSize.toFloat() / longestSide.toFloat()
        val targetWidth = max(1, (source.width * scale).roundToInt())
        val targetHeight = max(1, (source.height * scale).roundToInt())
        return Bitmap.createScaledBitmap(source, targetWidth, targetHeight, true)
    }
}
