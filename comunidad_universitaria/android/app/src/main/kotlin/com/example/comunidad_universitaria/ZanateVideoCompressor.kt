package com.example.comunidad_universitaria

import android.content.Context
import android.media.MediaMetadataRetriever
import android.net.Uri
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
import java.io.File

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
    private var activeTransformer: Transformer? = null
    private var activeProgressRunnable: Runnable? = null

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        cancelActive()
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
