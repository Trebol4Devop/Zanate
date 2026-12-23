import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:video_compress/video_compress.dart';
import '../config/supabase_config.dart';
import 'supabase_service.dart';

/// Excepción controlada para errores de validación, compresión o subida de archivos.
class StorageUploadException implements Exception {
  final String message;

  const StorageUploadException(this.message);

  @override
  String toString() => message;
}

/// Resultado de seleccionar una imagen junto con sus bytes para vista previa local.
class PickedImageData {
  final XFile file;
  final Uint8List bytes;
  final String name;

  const PickedImageData({
    required this.file,
    required this.bytes,
    required this.name,
  });
}

/// Resultado de seleccionar un video junto con sus metadatos básicos.
class PickedVideoData {
  final XFile file;
  final String name;
  final int sizeBytes;

  const PickedVideoData({
    required this.file,
    required this.name,
    required this.sizeBytes,
  });
}

class _CompressedImageResult {
  final Uint8List bytes;
  final bool reencodedAsJpeg;

  const _CompressedImageResult({
    required this.bytes,
    required this.reencodedAsJpeg,
  });
}

_CompressedImageResult _compressImageIsolate(Uint8List rawBytes) {
  if (rawBytes.length > StorageService.maxRawImageBytes) {
    throw const StorageUploadException(
      'La imagen supera el tamaño máximo permitido de 10 MB.',
    );
  }

  final decoded = img.decodeImage(rawBytes);
  if (decoded == null) {
    if (rawBytes.length <= StorageService.maxCompressedImageBytes) {
      return _CompressedImageResult(bytes: rawBytes, reencodedAsJpeg: false);
    }
    throw const StorageUploadException(
      'No se pudo procesar la imagen seleccionada. Intenta con otra foto.',
    );
  }

  img.Image working = decoded;
  if (working.width > StorageService.maxImageDimension ||
      working.height > StorageService.maxImageDimension) {
    if (working.width >= working.height) {
      working = img.copyResize(working, width: StorageService.maxImageDimension);
    } else {
      working = img.copyResize(working, height: StorageService.maxImageDimension);
    }
  }

  Uint8List encoded = Uint8List.fromList(
    img.encodeJpg(working, quality: StorageService.jpegQuality),
  );

  if (encoded.length > StorageService.maxCompressedImageBytes) {
    img.Image smaller = working;
    if (smaller.width > 1024 || smaller.height > 1024) {
      if (smaller.width >= smaller.height) {
        smaller = img.copyResize(smaller, width: 1024);
      } else {
        smaller = img.copyResize(smaller, height: 1024);
      }
    }
    encoded = Uint8List.fromList(img.encodeJpg(smaller, quality: 60));
  }

  if (encoded.length > StorageService.maxCompressedImageBytes) {
    throw const StorageUploadException(
      'La imagen sigue siendo demasiado pesada después de comprimirla.',
    );
  }

  return _CompressedImageResult(bytes: encoded, reencodedAsJpeg: true);
}

class StorageService {
  static final ImagePicker _picker = ImagePicker();

  static const int maxRawImageBytes = 10 * 1024 * 1024;
  static const int maxCompressedImageBytes = 2 * 1024 * 1024;
  static const int maxImageDimension = 1280;
  static const int jpegQuality = 78;
  static const int maxVideoBytes = 50 * 1024 * 1024;
  static const Duration maxVideoDuration = Duration(seconds: 45);
  static const Set<String> allowedVideoExtensions = {'mp4', 'webm', 'mov', 'm4v'};

  /// Cloudflare Worker URL for R2 storage operations.
  /// Replace with your deployed Worker URL.
  static const String _workerUrl = String.fromEnvironment(
    'R2_WORKER_URL',
    defaultValue:
        'https://comunidad-usac-storage.carlosdelcidramirez.workers.dev',
  );

  /// Comprime y redimensiona una imagen manteniendo su proporción.
  /// Lanza [StorageUploadException] si supera los límites permitidos.
  static Uint8List compressImageBytes(Uint8List rawBytes) {
    return _compressImageIsolate(rawBytes).bytes;
  }

  static Future<XFile?> pickSingleImage() async {
    try {
      return await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
    } catch (e) {
      debugPrint('Error seleccionando imagen: $e');
      return null;
    }
  }

  /// Selecciona una imagen y lee sus bytes para mostrar vista previa local inmediata.
  static Future<PickedImageData?> pickSingleImageWithPreview() async {
    final file = await pickSingleImage();
    if (file == null) return null;

    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw const StorageUploadException('La imagen seleccionada está vacía.');
    }
    if (bytes.length > maxRawImageBytes) {
      throw const StorageUploadException(
        'La imagen supera el máximo de 10 MB. Elige una más liviana.',
      );
    }

    return PickedImageData(
      file: file,
      bytes: bytes,
      name: file.name,
    );
  }

  static Future<List<XFile>> pickMultipleImages({int maxImages = 3}) async {
    try {
      final picked = await _picker.pickMultiImage(
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (picked.length > maxImages) {
        return picked.sublist(0, maxImages);
      }
      return picked;
    } catch (e) {
      debugPrint('Error seleccionando múltiples imágenes: $e');
      return [];
    }
  }

  /// Selecciona un video corto para publicaciones del foro y valida formato y tamaño.
  static Future<PickedVideoData?> pickSingleVideo() async {
    final XFile? file;
    try {
      file = await _picker.pickVideo(
        source: ImageSource.gallery,
        maxDuration: maxVideoDuration,
      );
    } catch (e) {
      debugPrint('Error seleccionando video: $e');
      throw const StorageUploadException(
        'No se pudo abrir el selector de video.',
      );
    }

    if (file == null) return null;

    final ext = _extractExtension(file.name);
    if (!allowedVideoExtensions.contains(ext)) {
      throw const StorageUploadException(
        'Formato no compatible. Usa videos MP4, WebM o MOV.',
      );
    }

    final sizeBytes = await file.length();
    if (sizeBytes <= 0) {
      throw const StorageUploadException('El video seleccionado está vacío.');
    }
    if (sizeBytes > maxVideoBytes) {
      throw const StorageUploadException(
        'El video supera el máximo permitido de 50 MB.',
      );
    }

    return PickedVideoData(
      file: file,
      name: file.name,
      sizeBytes: sizeBytes,
    );
  }

  /// Sube una imagen comprimida a Cloudflare R2 vía Worker autenticado.
  ///
  /// Cuando [throwOnError] es `true`, lanza [StorageUploadException] con un
  /// mensaje claro si algo falla en vez de devolver `null`.
  static Future<String?> uploadImageFile(
    XFile file, {
    String folder = 'listings',
    Uint8List? preloadedBytes,
    bool throwOnError = false,
    void Function(double progress)? onProgress,
  }) async {
    if (!SupabaseConfig.isConfigured || !SupabaseService.isAuthenticated) {
      if (throwOnError) {
        throw const StorageUploadException(
          'Debes iniciar sesión para subir imágenes.',
        );
      }
      return null;
    }

    try {
      final rawBytes = preloadedBytes ?? await file.readAsBytes();
      final _CompressedImageResult compressed;
      if (kIsWeb || rawBytes.length < 256 * 1024) {
        compressed = _compressImageIsolate(rawBytes);
      } else {
        compressed = await compute(_compressImageIsolate, rawBytes);
      }

      final originalExt = _extractExtension(file.name);
      final userId = SupabaseService.currentUserId ?? 'anon';
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final safeName = file.name.replaceAll(RegExp(r'[^a-zA-Z0-9.]'), '_');

      final String filename;
      final String contentType;
      if (compressed.reencodedAsJpeg) {
        final dotIndex = safeName.lastIndexOf('.');
        final baseName = dotIndex > 0 ? safeName.substring(0, dotIndex) : safeName;
        filename = '${userId}_${timestamp}_$baseName.jpg';
        contentType = 'image/jpeg';
      } else {
        filename = '${userId}_${timestamp}_$safeName';
        contentType = originalExt == 'png'
            ? 'image/png'
            : (originalExt == 'webp' ? 'image/webp' : 'image/jpeg');
      }

      return await _uploadBytes(
        bytes: compressed.bytes,
        folder: folder,
        filename: filename,
        contentType: contentType,
        throwOnError: throwOnError,
        onProgress: onProgress,
      );
    } on StorageUploadException catch (e) {
      if (throwOnError) rethrow;
      debugPrint('Error validando/comprimiendo imagen: ${e.message}');
      return null;
    } catch (e) {
      debugPrint('Error subiendo imagen a R2: $e');
      if (throwOnError) {
        throw const StorageUploadException(
          'No se pudo subir la imagen en este momento. Intenta de nuevo.',
        );
      }
      return null;
    }
  }

  /// Sube un video validado para publicaciones del foro.
  /// Primero verifica que no supere 50 MB y en Android/iOS intenta comprimirlo
  /// antes de enviarlo al Worker.
  static Future<String> uploadVideoFile(
    XFile file, {
    String folder = 'forum_videos',
    void Function(double progress)? onProgress,
  }) async {
    if (!SupabaseConfig.isConfigured || !SupabaseService.isAuthenticated) {
      throw const StorageUploadException(
        'Debes iniciar sesión para subir videos.',
      );
    }

    final ext = _extractExtension(file.name);
    if (!allowedVideoExtensions.contains(ext)) {
      throw const StorageUploadException(
        'Formato no compatible. Usa videos MP4, WebM o MOV.',
      );
    }

    final originalLength = await file.length();
    debugPrint(
      '[UploadVideo] start: ${file.name} (${(originalLength / (1024 * 1024)).toStringAsFixed(2)} MB)',
    );
    if (originalLength <= 0) {
      throw const StorageUploadException('El video seleccionado está vacío.');
    }
    if (originalLength > maxVideoBytes) {
      throw const StorageUploadException(
        'El video supera el máximo permitido de 50 MB.',
      );
    }

    Uint8List? compressedBytes;
    String uploadExt = ext;
    String uploadName = file.name;
    double uploadProgressStart = 0.0;

    final supportsNativeCompress = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);

    // Solo comprimimos videos mayores a 3 MB para evitar demoras innecesarias en clips cortos.
    const minBytesToCompress = 3 * 1024 * 1024;
    if (supportsNativeCompress &&
        file.path.isNotEmpty &&
        originalLength > minBytesToCompress) {
      onProgress?.call(0.05);
      uploadProgressStart = 0.55;
      Subscription? subscription;
      try {
        subscription = VideoCompress.compressProgress$.subscribe((percent) {
          final normalized = (percent / 100.0).clamp(0.0, 1.0);
          onProgress?.call(0.05 + normalized * 0.50);
        });

        // En Android, video_compress 3.1.4 pasa `Uri.parse(path)` a UriDataSource,
        // por lo que una ruta cruda `/data/...` sin esquema `file://` falla y retorna null.
        final primaryPath = defaultTargetPlatform == TargetPlatform.android &&
                !file.path.startsWith('file://') &&
                !file.path.startsWith('content://')
            ? Uri.file(file.path).toString()
            : file.path;

        MediaInfo? mediaInfo = await VideoCompress.compressVideo(
          primaryPath,
          quality: VideoQuality.MediumQuality,
          deleteOrigin: false,
          includeAudio: true,
          frameRate: 24,
        ).timeout(const Duration(seconds: 90));

        if (mediaInfo == null && primaryPath != file.path) {
          mediaInfo = await VideoCompress.compressVideo(
            file.path,
            quality: VideoQuality.MediumQuality,
            deleteOrigin: false,
            includeAudio: true,
            frameRate: 24,
          ).timeout(const Duration(seconds: 90));
        }

        final compressedFile = mediaInfo?.file;
        if (compressedFile != null && await compressedFile.exists()) {
          final compressedLength = await compressedFile.length();
          debugPrint(
            '[UploadVideo] compresión: ${(originalLength / (1024 * 1024)).toStringAsFixed(2)} MB -> ${(compressedLength / (1024 * 1024)).toStringAsFixed(2)} MB',
          );
          if (compressedLength > 0 && compressedLength < originalLength) {
            compressedBytes = await compressedFile.readAsBytes();
            uploadExt = 'mp4';
            final dotIdx = uploadName.lastIndexOf('.');
            final base = dotIdx > 0 ? uploadName.substring(0, dotIdx) : uploadName;
            uploadName = '$base.mp4';
          } else {
            debugPrint(
              '[UploadVideo] el comprimido no redujo tamaño; se sube original.',
            );
          }
        } else {
          debugPrint(
            '[UploadVideo] VideoCompress devolvió null (falló la transcodificación); se sube original.',
          );
        }
      } catch (e) {
        debugPrint('[UploadVideo] Error comprimiendo video, se usará original: $e');
        unawaited(VideoCompress.cancelCompression());
      } finally {
        subscription?.unsubscribe();
        unawaited(VideoCompress.deleteAllCache());
      }
    }

    final uploadBytes = compressedBytes ?? await file.readAsBytes();

    onProgress?.call(uploadProgressStart);

    final userId = SupabaseService.currentUserId ?? 'anon';
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final safeName = uploadName.replaceAll(RegExp(r'[^a-zA-Z0-9.]'), '_');
    final filename = '${userId}_${timestamp}_$safeName';

    final String contentType;
    switch (uploadExt) {
      case 'webm':
        contentType = 'video/webm';
        break;
      case 'mov':
        contentType = 'video/quicktime';
        break;
      default:
        contentType = 'video/mp4';
    }

    final url = await _uploadBytes(
      bytes: uploadBytes,
      folder: folder,
      filename: filename,
      contentType: contentType,
      throwOnError: true,
      onProgress: onProgress == null
          ? null
          : (p) => onProgress(
                uploadProgressStart + p * (1.0 - uploadProgressStart),
              ),
    );

    if (url == null || url.isEmpty) {
      throw const StorageUploadException('No se pudo completar la subida del video.');
    }
    return url;
  }

  static Future<String?> _uploadBytes({
    required Uint8List bytes,
    required String folder,
    required String filename,
    required String contentType,
    required bool throwOnError,
    void Function(double progress)? onProgress,
  }) async {
    onProgress?.call(0.05);
    final accessToken = SupabaseService.client.auth.currentSession?.accessToken;
    final authHeaders = <String, String>{
      'Content-Type': 'application/json',
      if (accessToken != null && accessToken.isNotEmpty)
        'Authorization': 'Bearer $accessToken',
    };

    // Paso 1: Solicitar permiso y URL de subida al Worker
    final uploadResponse = await http.post(
      Uri.parse('$_workerUrl/upload'),
      headers: authHeaders,
      body: jsonEncode({
        'folder': folder,
        'filename': filename,
        'contentType': contentType,
        'size': bytes.length,
      }),
    );

    if (uploadResponse.statusCode != 200) {
      debugPrint('Error getting upload URL: ${uploadResponse.statusCode}');
      if (throwOnError) {
        if (uploadResponse.statusCode == 401 || uploadResponse.statusCode == 403) {
          throw const StorageUploadException(
            'Tu sesión no tiene autorización para subir archivos.',
          );
        }
        if (uploadResponse.statusCode == 413) {
          throw const StorageUploadException(
            'El archivo supera el tamaño máximo permitido.',
          );
        }
        if (uploadResponse.statusCode == 429) {
          throw const StorageUploadException(
            'Demasiados envíos seguidos. Espera unos segundos e intenta de nuevo.',
          );
        }
        throw const StorageUploadException(
          'No se pudo preparar la subida del archivo.',
        );
      }
      return null;
    }

    final uploadData = jsonDecode(uploadResponse.body) as Map<String, dynamic>;
    final directUploadUrl = uploadData['directUploadUrl'] as String?;
    final presignedUploadUrl = uploadData['uploadUrl'] as String?;
    final returnedPublicUrl = uploadData['publicUrl'] as String?;
    onProgress?.call(0.12);

    // Paso 2: Subir archivo con progreso real por chunks (preferir directUploadUrl en Web)
    http.Response? putResponse;
    if (directUploadUrl != null && directUploadUrl.isNotEmpty) {
      putResponse = await _putBytesWithProgress(
        uri: Uri.parse(directUploadUrl),
        bytes: bytes,
        headers: {
          'Content-Type': contentType,
          if (accessToken != null && accessToken.isNotEmpty)
            'Authorization': 'Bearer $accessToken',
        },
        onProgress: onProgress,
      );
    } else if (presignedUploadUrl != null && presignedUploadUrl.isNotEmpty) {
      try {
        putResponse = await _putBytesWithProgress(
          uri: Uri.parse(presignedUploadUrl),
          bytes: bytes,
          headers: {'Content-Type': contentType},
          onProgress: onProgress,
        );
      } catch (e) {
        debugPrint('Error en PUT directo a R2: $e');
        if (throwOnError) {
          throw const StorageUploadException(
            'No se pudo guardar el archivo. Verifica tu conexión o intenta más tarde.',
          );
        }
        return null;
      }
    }

    if (putResponse == null || (putResponse.statusCode != 200 && putResponse.statusCode != 201)) {
      debugPrint('Error uploading to R2: ${putResponse?.statusCode}');
      if (throwOnError) {
        throw const StorageUploadException(
          'No se pudo completar la subida del archivo.',
        );
      }
      return null;
    }

    onProgress?.call(1.0);

    // Paso 3: Retornar URL pública
    return (returnedPublicUrl != null && returnedPublicUrl.isNotEmpty)
        ? returnedPublicUrl
        : '$_workerUrl/images/$folder/$filename';
  }

  /// Extrae la clave R2 (`folder/filename`) si la URL pertenece al Worker de almacenamiento.
  static String? extractR2KeyFromUrl(String? rawUrl) {
    if (rawUrl == null || rawUrl.trim().isEmpty) return null;
    final parsed = Uri.tryParse(rawUrl.trim());
    final workerUri = Uri.tryParse(_workerUrl);
    if (parsed == null || workerUri == null) return null;
    if (parsed.host.toLowerCase() != workerUri.host.toLowerCase()) return null;

    const marker = '/images/';
    final idx = parsed.path.indexOf(marker);
    if (idx == -1) return null;
    final key = parsed.path.substring(idx + marker.length).trim();
    if (key.isEmpty || !key.contains('/')) return null;
    return key;
  }

  /// Elimina de forma autenticada un archivo (imagen o video) almacenado en R2.
  /// Ignora URLs externas (como GIFs de Giphy/Tenor) y es best-effort.
  static Future<bool> deleteMediaUrl(String? rawUrl) async {
    final key = extractR2KeyFromUrl(rawUrl);
    if (key == null) return false;
    if (!SupabaseConfig.isConfigured || !SupabaseService.isAuthenticated) {
      return false;
    }

    final accessToken = SupabaseService.client.auth.currentSession?.accessToken;
    if (accessToken == null || accessToken.isEmpty) return false;

    try {
      final res = await http
          .delete(
            Uri.parse('$_workerUrl/images/$key'),
            headers: {'Authorization': 'Bearer $accessToken'},
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200 || res.statusCode == 204 || res.statusCode == 404) {
        return true;
      }
      debugPrint('Aviso eliminando medio R2 ($key): HTTP ${res.statusCode}');
      return false;
    } catch (e) {
      debugPrint('Aviso eliminando medio R2 ($key): $e');
      return false;
    }
  }

  /// Elimina en paralelo una lista de URLs de medios alojados en R2.
  static Future<void> deleteMediaUrls(Iterable<String?> urls) async {
    final uniqueKeys = urls
        .where((u) => u != null && u.trim().isNotEmpty)
        .map((u) => u!.trim())
        .toSet();
    if (uniqueKeys.isEmpty) return;
    await Future.wait(uniqueKeys.map(deleteMediaUrl));
  }

  static Future<http.Response> _putBytesWithProgress({
    required Uri uri,
    required Uint8List bytes,
    required Map<String, String> headers,
    void Function(double progress)? onProgress,
  }) async {
    if (onProgress == null || bytes.isEmpty) {
      return http.put(uri, headers: headers, body: bytes);
    }

    // Estima el progreso de red de forma fluida mientras esperamos la confirmación
    // real del servidor, sin retroceder nunca ni quedarse congelado.
    double displayed = 0.15;
    onProgress(displayed);
    final timer = Timer.periodic(const Duration(milliseconds: 140), (_) {
      final remaining = 0.94 - displayed;
      if (remaining > 0.005) {
        displayed += remaining * 0.18;
        onProgress(displayed);
      }
    });

    try {
      return await http.put(uri, headers: headers, body: bytes);
    } finally {
      timer.cancel();
    }
  }

  static String _extractExtension(String name) {
    final idx = name.lastIndexOf('.');
    if (idx < 0 || idx + 1 >= name.length) return '';
    return name.substring(idx + 1).toLowerCase().trim();
  }

  /// Converts a Supabase Storage URL to an R2 Worker URL.
  ///
  /// Supabase URL format:
  ///   https://hfvsstkfqszpjrsrwhql.supabase.co/storage/v1/object/public/marketplace/forum/file.jpg
  ///   or: https://hfvsstkfqszpjrsrwhql.supabase.co/storage/v1/object/sign/marketplace/forum/file.jpg?token=...
  ///
  /// R2 URL format:
  ///   https://worker-url/images/forum/file.jpg
  static String? convertSupabaseUrlToR2(String? supabaseUrl) {
    if (supabaseUrl == null || supabaseUrl.isEmpty) return null;

    // If already an R2 URL, return as-is
    if (supabaseUrl.contains('.workers.dev') ||
        supabaseUrl.contains('r2.cloudflarestorage.com')) {
      return supabaseUrl;
    }

    try {
      final uri = Uri.parse(supabaseUrl);

      // Extract path after 'marketplace/' or 'images/' or 'PEMTREE/'
      final pathSegments = uri.pathSegments;
      int bucketIndex = -1;

      for (int i = 0; i < pathSegments.length; i++) {
        final seg = pathSegments[i];
        if (seg == 'marketplace' || seg == 'images' || seg == 'PEMTREE') {
          bucketIndex = i;
          break;
        }
      }

      if (bucketIndex == -1 || bucketIndex + 1 >= pathSegments.length) {
        return null;
      }

      // Get the relative path after the bucket name
      final relativePath = pathSegments.sublist(bucketIndex + 1).join('/');
      return '$_workerUrl/images/$relativePath';
    } catch (e) {
      debugPrint('Error converting Supabase URL to R2: $e');
      return null;
    }
  }
}
