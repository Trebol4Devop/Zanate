/**
 * Zanate Web Media Compressor
 * - Imágenes: redimensionado + compresión JPEG acelerada por hardware (<canvas> + createImageBitmap).
 * - Videos: transcodificación por hardware vía WebCodecs + Mediabunny (carga lazy solo al subir video > 3 MB).
 */
(function () {
  'use strict';

  const SKIP_BITRATE_THRESHOLD_BPS = 1380000; // ~1.38 Mbps
  const STALL_TIMEOUT_MS = 25000;
  let mediabunnyPromise = null;

  function loadMediabunny() {
    if (!mediabunnyPromise) {
      const baseUrl = new URL('./vendor/mediabunny.min.mjs', document.baseURI).href;
      mediabunnyPromise = import(baseUrl).catch((err) => {
        mediabunnyPromise = null;
        throw err;
      });
    }
    return mediabunnyPromise;
  }

  function encodeCanvas(bitmap, targetWidth, targetHeight, mimeType, quality) {
    return new Promise((resolve, reject) => {
      const canvas = document.createElement('canvas');
      canvas.width = targetWidth;
      canvas.height = targetHeight;
      const ctx = canvas.getContext('2d', { alpha: mimeType === 'image/webp' });
      if (!ctx) {
        reject(new Error('No se pudo inicializar contexto 2D.'));
        return;
      }
      if (mimeType !== 'image/webp') {
        ctx.fillStyle = '#FFFFFF';
        ctx.fillRect(0, 0, targetWidth, targetHeight);
      }
      ctx.imageSmoothingEnabled = true;
      ctx.imageSmoothingQuality = 'high';
      ctx.drawImage(bitmap, 0, 0, targetWidth, targetHeight);
      canvas.toBlob(
        (blob) => {
          if (!blob) {
            reject(new Error('toBlob devolvió null.'));
            return;
          }
          blob.arrayBuffer().then(
            (buf) =>
              resolve({
                bytes: new Uint8Array(buf),
                actualMime: blob.type || mimeType,
              }),
            reject
          );
        },
        mimeType,
        quality
      );
    });
  }

  function fitWithinMaxDimension(width, height, maxDim) {
    if (width <= maxDim && height <= maxDim) {
      return { width, height };
    }
    if (width >= height) {
      return {
        width: maxDim,
        height: Math.max(1, Math.round((height * maxDim) / width)),
      };
    }
    return {
      width: Math.max(1, Math.round((width * maxDim) / height)),
      height: maxDim,
    };
  }

  async function compressImage(rawBytes, maxDimension, quality, maxOutputBytes) {
    if (typeof createImageBitmap !== 'function' || !rawBytes || rawBytes.byteLength === 0) {
      return null;
    }
    let bitmap = null;
    try {
      const blob = new Blob([rawBytes]);
      bitmap = await createImageBitmap(blob);
      const firstSize = fitWithinMaxDimension(bitmap.width, bitmap.height, maxDimension);

      // Preferir WebP (35–50% más liviano que JPEG); si el navegador no codifica WebP, cae a JPEG.
      let result = await encodeCanvas(bitmap, firstSize.width, firstSize.height, 'image/webp', quality);
      let mime = result.actualMime === 'image/webp' ? 'image/webp' : 'image/jpeg';
      if (mime !== 'image/webp') {
        result = await encodeCanvas(bitmap, firstSize.width, firstSize.height, 'image/jpeg', quality);
      }

      if (result.bytes.byteLength > maxOutputBytes) {
        const secondSize = fitWithinMaxDimension(bitmap.width, bitmap.height, 1024);
        result = await encodeCanvas(bitmap, secondSize.width, secondSize.height, mime, 0.6);
      }

      if (result.bytes.byteLength > maxOutputBytes) {
        return null;
      }

      const ext = mime === 'image/webp' ? 'webp' : 'jpg';
      return {
        bytes: result.bytes,
        ext,
        contentType: mime,
      };
    } catch (err) {
      console.warn('[ZanateWebMedia] Fallback de compresión de imagen:', err);
      return null;
    } finally {
      if (bitmap && typeof bitmap.close === 'function') {
        bitmap.close();
      }
    }
  }

  function computeEvenTargetSize(displayWidth, displayHeight, maxMinor) {
    if (!displayWidth || !displayHeight) {
      return { width: undefined, height: undefined };
    }
    const shortSide = Math.min(displayWidth, displayHeight);
    if (shortSide <= maxMinor) {
      const w = Math.max(2, Math.floor(displayWidth / 2) * 2);
      const h = Math.max(2, Math.floor(displayHeight / 2) * 2);
      return { width: w, height: h };
    }
    const scale = maxMinor / shortSide;
    const w = Math.max(2, Math.round((displayWidth * scale) / 2) * 2);
    const h = Math.max(2, Math.round((displayHeight * scale) / 2) * 2);
    return { width: w, height: h };
  }

  async function runConversionAttempt(mb, blob, attemptConfig, onProgress) {
    const input = new mb.Input({
      formats: mb.ALL_FORMATS,
      source: new mb.BlobSource(blob),
    });

    try {
      const target = new mb.BufferTarget();
      const output = new mb.Output({
        format: attemptConfig.format,
        target,
      });

      const conversion = await mb.Conversion.init({
        input,
        output,
        video: attemptConfig.video,
        audio: {},
      });

      if (!conversion.isValid) {
        return null;
      }

      let lastProgress = -1;
      let lastChangeAt = Date.now();
      let stalled = false;

      conversion.onProgress = (progress) => {
        const clamped = Math.max(0, Math.min(1, Number(progress) || 0));
        const pct = Math.round(clamped * 100);
        if (pct !== lastProgress) {
          lastProgress = pct;
          lastChangeAt = Date.now();
          if (typeof onProgress === 'function') {
            onProgress(clamped);
          }
        }
      };

      const watchdog = setInterval(() => {
        if (Date.now() - lastChangeAt > STALL_TIMEOUT_MS) {
          stalled = true;
          clearInterval(watchdog);
          if (typeof conversion.cancel === 'function') {
            conversion.cancel().catch(() => {});
          }
        }
      }, 1500);

      try {
        await conversion.execute();
      } finally {
        clearInterval(watchdog);
      }

      if (stalled || !target.buffer || target.buffer.byteLength === 0) {
        return null;
      }

      return {
        bytes: new Uint8Array(target.buffer),
        ext: attemptConfig.ext,
        contentType: attemptConfig.contentType,
      };
    } finally {
      if (typeof input.dispose === 'function') {
        input.dispose();
      }
    }
  }

  async function compressVideo(rawBytes, options, onProgress) {
    const originalBytes = rawBytes ? rawBytes.byteLength : 0;
    if (originalBytes === 0) {
      return { skipped: true, reason: 'empty' };
    }
    if (typeof VideoEncoder !== 'function' || typeof VideoDecoder !== 'function') {
      return { skipped: true, reason: 'no_webcodecs' };
    }

    const targetBitrate = (options && options.videoBitrate) || 1100000;
    const maxMinor = (options && options.maxMinor) || 540;
    const frameRate = (options && options.frameRate) || 24;
    const startTime = performance.now();

    let mb;
    try {
      mb = await loadMediabunny();
    } catch (err) {
      console.warn('[ZanateWebMedia] No se pudo cargar Mediabunny:', err);
      return { skipped: true, reason: 'loader_failed' };
    }

    const blob = new Blob([rawBytes]);
    let durationSec = 0;
    let displayWidth = 0;
    let displayHeight = 0;

    // Paso 1: Inspección rápida de duración y bitrate
    const probeInput = new mb.Input({
      formats: mb.ALL_FORMATS,
      source: new mb.BlobSource(blob),
    });
    try {
      durationSec = await probeInput.computeDuration();
      const videoTrack = await probeInput.getPrimaryVideoTrack();
      if (videoTrack) {
        displayWidth = videoTrack.displayWidth || videoTrack.codedWidth || 0;
        displayHeight = videoTrack.displayHeight || videoTrack.codedHeight || 0;
      }
    } catch (err) {
      console.warn('[ZanateWebMedia] No se pudo inspeccionar video:', err);
      return { skipped: true, reason: 'probe_failed' };
    } finally {
      if (typeof probeInput.dispose === 'function') {
        probeInput.dispose();
      }
    }

    if (durationSec > 0) {
      const currentBitrateBps = (originalBytes * 8) / durationSec;
      console.info(
        `[ZanateWebMedia] Inspección: ${(originalBytes / (1024 * 1024)).toFixed(2)} MB, ` +
          `${displayWidth}x${displayHeight}, ${durationSec.toFixed(1)}s, ` +
          `${Math.round(currentBitrateBps / 1000)} kbps`
      );
      if (currentBitrateBps <= SKIP_BITRATE_THRESHOLD_BPS) {
        return { skipped: true, reason: 'already_compact', originalBytes };
      }
    }

    const targetSize = computeEvenTargetSize(displayWidth, displayHeight, maxMinor);
    const baseVideo = {
      ...(targetSize.width ? { width: targetSize.width } : {}),
      ...(targetSize.height ? { height: targetSize.height } : {}),
      frameRate,
      bitrate: targetBitrate,
      keyFrameInterval: 2,
      forceTranscode: true,
    };

    // Paso 2: Preferir MP4 H.264 (universal iOS/Android/Web); fallback a WebM VP9/VP8 si el navegador no tiene encoder AVC.
    const attempts = [
      {
        format: new mb.Mp4OutputFormat({ fastStart: 'in-memory' }),
        video: { ...baseVideo, codec: 'avc' },
        ext: 'mp4',
        contentType: 'video/mp4',
      },
      {
        format: new mb.WebMOutputFormat(),
        video: { ...baseVideo, codec: 'vp9' },
        ext: 'webm',
        contentType: 'video/webm',
      },
      {
        format: new mb.WebMOutputFormat(),
        video: { ...baseVideo, codec: 'vp8' },
        ext: 'webm',
        contentType: 'video/webm',
      },
    ];

    for (const attempt of attempts) {
      try {
        const result = await runConversionAttempt(mb, blob, attempt, onProgress);
        if (result && result.bytes && result.bytes.byteLength > 0) {
          const elapsedMs = Math.round(performance.now() - startTime);
          console.info(
            `[ZanateWebMedia] Compresión OK (${result.ext}, ${elapsedMs}ms): ` +
              `${(originalBytes / (1024 * 1024)).toFixed(2)} MB -> ` +
              `${(result.bytes.byteLength / (1024 * 1024)).toFixed(2)} MB`
          );
          if (result.bytes.byteLength < originalBytes) {
            return {
              skipped: false,
              bytes: result.bytes,
              ext: result.ext,
              contentType: result.contentType,
              originalBytes,
              compressedBytes: result.bytes.byteLength,
              elapsedMs,
            };
          }
          return { skipped: true, reason: 'not_smaller', originalBytes };
        }
      } catch (err) {
        console.warn(`[ZanateWebMedia] Intento ${attempt.ext} falló:`, err);
      }
    }

    return { skipped: true, reason: 'unsupported' };
  }

  window.zanateMediaCompressor = {
    compressImage,
    compressVideo,
  };
})();
