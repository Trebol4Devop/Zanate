package com.example.comunidad_universitaria

import android.content.Context
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.otaliastudios.transcoder.Transcoder
import com.otaliastudios.transcoder.TranscoderListener
import com.otaliastudios.transcoder.resize.AtMostResizer
import com.otaliastudios.transcoder.strategy.DefaultAudioStrategy
import com.otaliastudios.transcoder.strategy.DefaultVideoStrategy
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Future

/**
 * Compresor nativo por hardware (MediaCodec vía com.otaliastudios.transcoder)
 * con tope real de bitrate de video y audio AAC.
 *
 * Resuelve dos limitaciones de `video_compress 3.1.4`:
 * 1. `VideoQuality.MediumQuality` no fija tope de bitrate ni `frameRate`,
 *    provocando archivos más grandes que el original (~3–4 Mbps).
 * 2. `DefaultAudioStrategy` sin `bitRate(...)` estima hasta ~1.15 Mbps de audio.
 */
class ZanateVideoCompressor(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL_NAME = "zanate/video_compress"
        private const val TAG = "ZanateVideoCompressor"
        private const val DEFAULT_TARGET_VIDEO_BPS = 1_100_000L // 1.1 Mbps
        private const val DEFAULT_TARGET_AUDIO_BPS = 96_000L    // 96 kbps AAC
        private const val DEFAULT_MAX_MINOR = 540
        private const val DEFAULT_MAX_MAJOR = 960
        private const val DEFAULT_FRAME_RATE = 24
        private const val SKIP_BITRATE_THRESHOLD_BPS = 1_380_000L // ~1.38 Mbps total
    }

    private val channel = MethodChannel(messenger, CHANNEL_NAME)
    private val mainHandler = Handler(Looper.getMainLooper())
    private var activeFuture: Future<Void>? = null

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        activeFuture?.cancel(true)
        activeFuture = null
        channel.setMethodCallHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "compressVideo" -> handleCompress(call, result)
            "cancelCompression" -> {
                activeFuture?.cancel(true)
                activeFuture = null
                result.success(true)
            }
            "clearCache" -> {
                val dir = cacheDir()
                val deleted = dir.deleteRecursively()
                result.success(deleted)
            }
            else -> result.notImplemented()
        }
    }

    private fun cacheDir(): File {
        val base = context.cacheDir
        val dir = File(base, "zanate_video_compress")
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

        val targetVideoBps = (call.argument<Number>("videoBitrate")?.toLong())
            ?: DEFAULT_TARGET_VIDEO_BPS
        val targetAudioBps = (call.argument<Number>("audioBitrate")?.toLong())
            ?: DEFAULT_TARGET_AUDIO_BPS
        val maxMinor = (call.argument<Number>("maxMinor")?.toInt())
            ?: DEFAULT_MAX_MINOR
        val maxMajor = (call.argument<Number>("maxMajor")?.toInt())
            ?: DEFAULT_MAX_MAJOR
        val frameRate = (call.argument<Number>("frameRate")?.toInt())
            ?: DEFAULT_FRAME_RATE

        val normalizedFilePath = if (rawPath.startsWith("file://")) {
            Uri.parse(rawPath).path ?: rawPath.removePrefix("file://")
        } else {
            rawPath
        }
        val isContentUri = rawPath.startsWith("content://")
        val sourceFile = if (!isContentUri) File(normalizedFilePath) else null

        if (sourceFile != null && !sourceFile.exists()) {
            result.error("FILE_NOT_FOUND", "No se encontró el video en $normalizedFilePath", null)
            return
        }

        val originalBytes = sourceFile?.length() ?: queryContentLength(Uri.parse(rawPath))
        val metadata = inspectVideo(rawPath, isContentUri, normalizedFilePath)

        // Si ya viene por debajo del bitrate objetivo, evitar transcodificación inútil.
        if (originalBytes > 0L && metadata.durationMs > 0L) {
            val currentBitrateBps = (originalBytes * 8L * 1000L) / metadata.durationMs
            Log.i(
                TAG,
                "Inspección: ${"%.2f".format(originalBytes / (1024.0 * 1024.0))} MB, " +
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

        val outFile = File(cacheDir(), "vid_${System.currentTimeMillis()}.mp4")
        val startTimeMs = System.currentTimeMillis()

        val videoStrategy = DefaultVideoStrategy.Builder(AtMostResizer(maxMinor, maxMajor))
            .bitRate(targetVideoBps)
            .frameRate(frameRate)
            .keyFrameInterval(2f)
            .build()

        val audioStrategy = DefaultAudioStrategy.builder()
            .bitRate(targetAudioBps)
            .channels(2)
            .sampleRate(44100)
            .build()

        val builder = Transcoder.into(outFile.absolutePath)
            .setVideoTrackStrategy(videoStrategy)
            .setAudioTrackStrategy(audioStrategy)
            .setListenerHandler(mainHandler)

        if (isContentUri) {
            builder.addDataSource(context, Uri.parse(rawPath))
        } else {
            builder.addDataSource(normalizedFilePath)
        }

        var replied = false
        var lastReportedPercent = -1

        activeFuture?.cancel(true)
        activeFuture = builder.setListener(object : TranscoderListener {
            override fun onTranscodeProgress(progress: Double) {
                val clamped = progress.coerceIn(0.0, 1.0)
                val pct = (clamped * 100).toInt()
                if (pct != lastReportedPercent) {
                    lastReportedPercent = pct
                    channel.invokeMethod("progress", clamped)
                }
            }

            override fun onTranscodeCompleted(successCode: Int) {
                activeFuture = null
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
                    "Compresión OK en ${elapsedMs}ms: " +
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

            override fun onTranscodeCanceled() {
                activeFuture = null
                outFile.delete()
                if (replied) return
                replied = true
                result.success(
                    mapOf(
                        "skipped" to true,
                        "reason" to "canceled",
                    )
                )
            }

            override fun onTranscodeFailed(exception: Throwable) {
                activeFuture = null
                outFile.delete()
                Log.e(TAG, "Falló la compresión de video: ${exception.message}", exception)
                if (replied) return
                replied = true
                result.success(
                    mapOf(
                        "skipped" to true,
                        "reason" to "failed",
                        "error" to (exception.message ?: exception.javaClass.simpleName),
                    )
                )
            }
        }).transcode()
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
