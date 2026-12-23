package com.example.comunidad_universitaria

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.annotation.OptIn
import androidx.media3.common.Effect
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.FrameDropEffect
import androidx.media3.effect.Presentation
import androidx.media3.transformer.Composition
import androidx.media3.transformer.DefaultEncoderFactory
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.ProgressHolder
import androidx.media3.transformer.Transformer
import androidx.media3.transformer.VideoEncoderSettings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors

/**
 * Compresor nativo por hardware usando Jetpack Media3 Transformer (1.9.2).
 *
 * Ventajas frente a `video_compress` / `com.otaliastudios.transcoder`:
 * 1. Sin deadlock de buffers de audio en dispositivos MediaTek / Android 13–16
 *    (hace transmux directo del audio AAC cuando ya es compatible).
 * 2. Tope real de bitrate de video (1.1 Mbps @ 24 fps) y resolución (máx. lado corto 540px)
 *    sin escalar hacia arriba videos pequeños.
 * 3. Salto instantáneo cuando el video ya tiene bitrate compacto (<= 1.38 Mbps).
 */
@OptIn(UnstableApi::class)
class ZanateVideoCompressor(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL_NAME = "zanate/video_compress"
        private const val TAG = "ZanateVideoCompressor"
        private const val DEFAULT_TARGET_VIDEO_BPS = 1_100_000 // 1.1 Mbps
        private const val DEFAULT_MAX_MINOR = 540
        private const val DEFAULT_FRAME_RATE = 24
        private const val SKIP_BITRATE_THRESHOLD_BPS = 1_380_000L // ~1.38 Mbps total
        private const val PROGRESS_POLL_MS = 180L
        private const val STALL_TIMEOUT_MS = 20_000L
    }

    private val channel = MethodChannel(messenger, CHANNEL_NAME)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val imageExecutor = Executors.newSingleThreadExecutor()
    private var activeTransformer: Transformer? = null
    private var activeProgressRunnable: Runnable? = null

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        cancelActive()
        imageExecutor.shutdownNow()
        channel.setMethodCallHandler(null)
    }

    private fun cancelActive() {
        activeProgressRunnable?.let { mainHandler.removeCallbacks(it) }
        activeProgressRunnable = null
        try {
            activeTransformer?.cancel()
        } catch (_: Exception) {
        }
        activeTransformer = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "compressImage" -> handleCompressImage(call, result)
            "compressVideo" -> handleCompress(call, result)
            "cancelCompression" -> {
                cancelActive()
                result.success(true)
            }
            "clearCache" -> {
                val deleted = cacheDir().deleteRecursively()
                result.success(deleted)
            }
            else -> result.notImplemented()
        }
    }

    private fun handleCompressImage(call: MethodCall, result: MethodChannel.Result) {
        val rawBytes = call.argument<ByteArray>("bytes")
        if (rawBytes == null || rawBytes.isEmpty()) {
            result.success(null)
            return
        }
        val maxDimension = (call.argument<Number>("maxDimension")?.toInt()) ?: 1280
        val quality = (call.argument<Number>("quality")?.toInt()) ?: 76
        val maxOutputBytes = (call.argument<Number>("maxOutputBytes")?.toInt())
            ?: (2 * 1024 * 1024)

        imageExecutor.execute {
            try {
                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeByteArray(rawBytes, 0, rawBytes.size, bounds)
                val srcW = bounds.outWidth
                val srcH = bounds.outHeight
                if (srcW <= 0 || srcH <= 0) {
                    mainHandler.post { result.success(null) }
                    return@execute
                }

                var sampleSize = 1
                while ((srcW / (sampleSize * 2)) >= maxDimension &&
                    (srcH / (sampleSize * 2)) >= maxDimension
                ) {
                    sampleSize *= 2
                }

                val decodeOpts = BitmapFactory.Options().apply { inSampleSize = sampleSize }
                var bitmap = BitmapFactory.decodeByteArray(rawBytes, 0, rawBytes.size, decodeOpts)
                if (bitmap == null) {
                    mainHandler.post { result.success(null) }
                    return@execute
                }

                bitmap = applyExifOrientation(bitmap, rawBytes)

                val longest = maxOf(bitmap.width, bitmap.height)
                if (longest > maxDimension) {
                    val scale = maxDimension.toFloat() / longest.toFloat()
                    val dstW = (bitmap.width * scale).toInt().coerceAtLeast(1)
                    val dstH = (bitmap.height * scale).toInt().coerceAtLeast(1)
                    val scaled = Bitmap.createScaledBitmap(bitmap, dstW, dstH, true)
                    if (scaled !== bitmap) {
                        bitmap.recycle()
                        bitmap = scaled
                    }
                }

                val format = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    Bitmap.CompressFormat.WEBP_LOSSY
                } else {
                    @Suppress("DEPRECATION")
                    Bitmap.CompressFormat.WEBP
                }

                fun encode(bmp: Bitmap, q: Int): ByteArray {
                    val out = ByteArrayOutputStream()
                    bmp.compress(format, q, out)
                    return out.toByteArray()
                }

                var encoded = encode(bitmap, quality)
                if (encoded.size > maxOutputBytes) {
                    val curLongest = maxOf(bitmap.width, bitmap.height)
                    if (curLongest > 1024) {
                        val scale = 1024f / curLongest.toFloat()
                        val dstW = (bitmap.width * scale).toInt().coerceAtLeast(1)
                        val dstH = (bitmap.height * scale).toInt().coerceAtLeast(1)
                        val smaller = Bitmap.createScaledBitmap(bitmap, dstW, dstH, true)
                        if (smaller !== bitmap) {
                            bitmap.recycle()
                            bitmap = smaller
                        }
                    }
                    encoded = encode(bitmap, 60)
                }

                val finalWidth = bitmap.width
                val finalHeight = bitmap.height
                bitmap.recycle()

                Log.i(
                    TAG,
                    "Imagen WebP: ${rawBytes.size / 1024} KB (${srcW}x${srcH}) -> " +
                        "${encoded.size / 1024} KB (${finalWidth}x${finalHeight})"
                )

                mainHandler.post {
                    result.success(
                        mapOf(
                            "bytes" to encoded,
                            "ext" to "webp",
                            "contentType" to "image/webp",
                            "resized" to (srcW > maxDimension || srcH > maxDimension),
                        )
                    )
                }
            } catch (e: Exception) {
                Log.w(TAG, "Error comprimiendo imagen nativa: ${e.message}")
                mainHandler.post { result.success(null) }
            }
        }
    }

    private fun applyExifOrientation(bitmap: Bitmap, rawBytes: ByteArray): Bitmap {
        return try {
            val exif = ExifInterface(ByteArrayInputStream(rawBytes))
            val orientation = exif.getAttributeInt(
                ExifInterface.TAG_ORIENTATION,
                ExifInterface.ORIENTATION_NORMAL,
            )
            val matrix = Matrix()
            when (orientation) {
                ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
                ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
                ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
                ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.postScale(-1f, 1f)
                ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.postScale(1f, -1f)
                ExifInterface.ORIENTATION_TRANSPOSE -> {
                    matrix.postRotate(90f)
                    matrix.postScale(-1f, 1f)
                }
                ExifInterface.ORIENTATION_TRANSVERSE -> {
                    matrix.postRotate(270f)
                    matrix.postScale(-1f, 1f)
                }
                else -> return bitmap
            }
            val transformed = Bitmap.createBitmap(
                bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true
            )
            if (transformed !== bitmap) {
                bitmap.recycle()
            }
            transformed
        } catch (_: Exception) {
            bitmap
        }
    }

    private fun cacheDir(): File {
        val dir = File(context.cacheDir, "zanate_video_compress")
        if (!dir.exists()) {
            dir.mkdirs()
        }
        return dir
    }

    private fun handleCompress(call: MethodCall, result: MethodChannel.Result) {
        val rawPath = call.argument<String>("path")?.trim().orEmpty()
        if (rawPath.isEmpty()) {
            result.error("INVALID_PATH", "Ruta de video vacía", null)
            return
        }

        val targetVideoBps = (call.argument<Number>("videoBitrate")?.toInt())
            ?: DEFAULT_TARGET_VIDEO_BPS
        val maxMinor = (call.argument<Number>("maxMinor")?.toInt())
            ?: DEFAULT_MAX_MINOR
        val frameRate = (call.argument<Number>("frameRate")?.toInt())
            ?: DEFAULT_FRAME_RATE

        val isContentUri = rawPath.startsWith("content://")
        val normalizedFilePath = if (rawPath.startsWith("file://")) {
            Uri.parse(rawPath).path ?: rawPath.removePrefix("file://")
        } else {
            rawPath
        }
        val sourceFile = if (!isContentUri) File(normalizedFilePath) else null

        if (sourceFile != null && !sourceFile.exists()) {
            result.error("FILE_NOT_FOUND", "No se encontró el video en $normalizedFilePath", null)
            return
        }

        val originalBytes = sourceFile?.length() ?: queryContentLength(Uri.parse(rawPath))
        val metadata = inspectVideo(rawPath, isContentUri, normalizedFilePath)

        if (originalBytes > 0L && metadata.durationMs > 0L) {
            val currentBitrateBps = (originalBytes * 8L * 1000L) / metadata.durationMs
            Log.i(
                TAG,
                "Inspección Media3: ${"%.2f".format(originalBytes / (1024.0 * 1024.0))} MB, " +
                    "${metadata.width}x${metadata.height}, " +
                    "${"%.1f".format(metadata.durationMs / 1000.0)}s, " +
                    "${currentBitrateBps / 1000} kbps"
            )
            if (currentBitrateBps <= SKIP_BITRATE_THRESHOLD_BPS) {
                result.success(
                    mapOf(
                        "skipped" to true,
                        "reason" to "already_compact",
                        "originalBytes" to originalBytes,
                        "bitrateBps" to currentBitrateBps,
                        "durationMs" to metadata.durationMs,
                    )
                )
                return
            }
        }

        cancelActive()

        val sourceUri = if (isContentUri) {
            Uri.parse(rawPath)
        } else {
            Uri.fromFile(File(normalizedFilePath))
        }

        val outFile = File(cacheDir(), "vid_${System.currentTimeMillis()}.mp4")
        val startTimeMs = System.currentTimeMillis()

        // Calcular lado corto objetivo sin escalar hacia arriba videos pequeños.
        val sourceShortSide = if (metadata.width > 0 && metadata.height > 0) {
            minOf(metadata.width, metadata.height)
        } else {
            maxMinor
        }
        val targetShortSide = (minOf(sourceShortSide, maxMinor) / 2) * 2 // par para H.264

        val videoEffects = mutableListOf<Effect>(
            Presentation.createForShortSide(targetShortSide.coerceAtLeast(240)),
        )
        if (frameRate in 15..30) {
            videoEffects.add(FrameDropEffect.createDefaultFrameDropEffect(frameRate.toFloat()))
        }

        val editedMediaItem = EditedMediaItem.Builder(MediaItem.fromUri(sourceUri))
            .setEffects(Effects(emptyList(), videoEffects))
            .build()

        val encoderFactory = DefaultEncoderFactory.Builder(context)
            .setRequestedVideoEncoderSettings(
                VideoEncoderSettings.Builder()
                    .setBitrate(targetVideoBps)
                    .build()
            )
            .build()

        var replied = false
        val progressHolder = ProgressHolder()
        var lastProgressPct = -1
        var lastProgressChangeMs = startTimeMs

        lateinit var transformer: Transformer
        transformer = Transformer.Builder(context)
            .setVideoMimeType(MimeTypes.VIDEO_H264)
            .setAudioMimeType(MimeTypes.AUDIO_AAC)
            .setEncoderFactory(encoderFactory)
            .addListener(object : Transformer.Listener {
                override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                    activeProgressRunnable?.let { mainHandler.removeCallbacks(it) }
                    activeProgressRunnable = null
                    activeTransformer = null

                    if (replied) return
                    replied = true

                    val elapsedMs = System.currentTimeMillis() - startTimeMs
                    if (!outFile.exists() || outFile.length() <= 0L) {
                        outFile.delete()
                        result.success(
                            mapOf(
                                "skipped" to true,
                                "reason" to "empty_output",
                                "elapsedMs" to elapsedMs,
                            )
                        )
                        return
                    }

                    val compressedBytes = outFile.length()
                    Log.i(
                        TAG,
                        "Media3 compresión OK en ${elapsedMs}ms: " +
                            "${"%.2f".format(originalBytes / (1024.0 * 1024.0))} MB -> " +
                            "${"%.2f".format(compressedBytes / (1024.0 * 1024.0))} MB"
                    )
                    channel.invokeMethod("progress", 1.0)
                    result.success(
                        mapOf(
                            "skipped" to false,
                            "path" to outFile.absolutePath,
                            "originalBytes" to originalBytes,
                            "compressedBytes" to compressedBytes,
                            "elapsedMs" to elapsedMs,
                        )
                    )
                }

                override fun onError(
                    composition: Composition,
                    exportResult: ExportResult,
                    exportException: ExportException,
                ) {
                    activeProgressRunnable?.let { mainHandler.removeCallbacks(it) }
                    activeProgressRunnable = null
                    activeTransformer = null
                    outFile.delete()

                    Log.e(
                        TAG,
                        "Media3 falló compresión (${exportException.errorCodeName}): ${exportException.message}",
                        exportException,
                    )
                    if (replied) return
                    replied = true
                    result.success(
                        mapOf(
                            "skipped" to true,
                            "reason" to "failed",
                            "error" to "${exportException.errorCodeName}: ${exportException.message}",
                        )
                    )
                }
            })
            .build()

        activeTransformer = transformer

        val pollRunnable = object : Runnable {
            override fun run() {
                if (replied || activeTransformer !== transformer) return
                val state = transformer.getProgress(progressHolder)
                val now = System.currentTimeMillis()
                if (state == Transformer.PROGRESS_STATE_AVAILABLE) {
                    val pct = progressHolder.progress.coerceIn(0, 100)
                    if (pct != lastProgressPct) {
                        lastProgressPct = pct
                        lastProgressChangeMs = now
                        channel.invokeMethod("progress", pct / 100.0)
                    }
                }
                if (now - lastProgressChangeMs > STALL_TIMEOUT_MS) {
                    Log.w(TAG, "Media3 sin avance por ${STALL_TIMEOUT_MS}ms; cancelando compresión.")
                    replied = true
                    cancelActive()
                    outFile.delete()
                    result.success(
                        mapOf(
                            "skipped" to true,
                            "reason" to "stalled",
                        )
                    )
                    return
                }
                mainHandler.postDelayed(this, PROGRESS_POLL_MS)
            }
        }
        activeProgressRunnable = pollRunnable

        try {
            transformer.start(editedMediaItem, outFile.absolutePath)
            mainHandler.postDelayed(pollRunnable, PROGRESS_POLL_MS)
        } catch (e: Exception) {
            cancelActive()
            outFile.delete()
            Log.e(TAG, "Error iniciando Media3 Transformer: ${e.message}", e)
            if (!replied) {
                replied = true
                result.success(
                    mapOf(
                        "skipped" to true,
                        "reason" to "start_failed",
                        "error" to (e.message ?: e.javaClass.simpleName),
                    )
                )
            }
        }
    }

    private data class VideoMeta(
        val durationMs: Long = 0L,
        val width: Int = 0,
        val height: Int = 0,
    )

    private fun inspectVideo(
        rawPath: String,
        isContentUri: Boolean,
        filePath: String,
    ): VideoMeta {
        val retriever = MediaMetadataRetriever()
        return try {
            if (isContentUri) {
                retriever.setDataSource(context, Uri.parse(rawPath))
            } else {
                retriever.setDataSource(filePath)
            }
            val durationMs = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                ?.toLongOrNull() ?: 0L
            val width = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)
                ?.toIntOrNull() ?: 0
            val height = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)
                ?.toIntOrNull() ?: 0
            VideoMeta(durationMs = durationMs, width = width, height = height)
        } catch (e: Exception) {
            Log.w(TAG, "No se pudo leer metadata del video: ${e.message}")
            VideoMeta()
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun queryContentLength(uri: Uri): Long {
        return try {
            context.contentResolver.openAssetFileDescriptor(uri, "r")?.use { it.length } ?: 0L
        } catch (_: Exception) {
            0L
        }
    }
}
