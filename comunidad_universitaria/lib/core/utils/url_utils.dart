import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

class UrlUtils {
  /// Origen público de producción usado al generar enlaces compartibles fuera de web.
  static const String defaultSiteUrl = String.fromEnvironment(
    'PUBLIC_SITE_URL',
    defaultValue: 'https://zanate.pages.dev',
  );

  static String currentSiteUrl([String path = '']) {
    final origin = _resolveOrigin();
    if (path.isEmpty) return origin;
    final normalized = path.startsWith('/') ? path : '/$path';
    return '$origin$normalized';
  }

  static String _resolveOrigin({Uri? baseOverride, bool? isWebOverride}) {
    final onWeb = isWebOverride ?? kIsWeb;
    if (onWeb) {
      final base = baseOverride ?? Uri.base;
      final scheme = base.scheme.toLowerCase();
      if ((scheme == 'http' || scheme == 'https') && base.host.isNotEmpty) {
        return base.origin;
      }
    }
    return defaultSiteUrl.endsWith('/')
        ? defaultSiteUrl.substring(0, defaultSiteUrl.length - 1)
        : defaultSiteUrl;
  }

  @visibleForTesting
  static String buildSiteUrl({
    String path = '',
    Uri? baseOverride,
    bool? isWebOverride,
  }) {
    final origin = _resolveOrigin(
      baseOverride: baseOverride,
      isWebOverride: isWebOverride,
    );
    if (path.isEmpty) return origin;
    final normalized = path.startsWith('/') ? path : '/$path';
    return '$origin$normalized';
  }

  static Future<bool> openUrl(BuildContext context, String urlString) async {
    try {
      String formattedUrl = urlString.trim();
      if (formattedUrl.isEmpty) return false;

      if (!formattedUrl.startsWith('http://') &&
          !formattedUrl.startsWith('https://') &&
          !formattedUrl.startsWith('mailto:') &&
          !formattedUrl.startsWith('tel:')) {
        formattedUrl = 'https://$formattedUrl';
      }

      final uri = Uri.parse(formattedUrl);
      final allowedScheme = {'http', 'https', 'mailto', 'tel'};
      if (!allowedScheme.contains(uri.scheme.toLowerCase()) ||
          ((uri.scheme == 'http' || uri.scheme == 'https') &&
              (uri.host.isEmpty || uri.userInfo.isNotEmpty))) {
        throw const FormatException('Unsupported external URL');
      }

      var launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        launched = await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
      if (launched) return true;

      if (context.mounted) {
        copyToClipboard(
          context,
          formattedUrl,
          message:
              'No se pudo abrir el enlace. Se copió para que puedas pegarlo.',
        );
      }
      return false;
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudo abrir el enlace. Comprueba que sea válido e inténtalo de nuevo.',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
      return false;
    }
  }

  /// Determina si se debe copiar al portapapeles en lugar de invocar `share_plus`.
  ///
  /// En navegadores de escritorio (Linux/Windows/macOS), `share_plus` hace
  /// fallback a `mailto:` cuando no hay soporte nativo de `navigator.share`.
  @visibleForTesting
  static bool shouldCopyInsteadOfShare({
    bool? isWebOverride,
    TargetPlatform? platformOverride,
  }) {
    final onWeb = isWebOverride ?? kIsWeb;
    if (!onWeb) return false;
    final platform = platformOverride ?? defaultTargetPlatform;
    return platform != TargetPlatform.android && platform != TargetPlatform.iOS;
  }

  static Future<void> shareContent(
    BuildContext context, {
    required String text,
    String? subject,
    String copiedMessage = 'Enlace copiado al portapapeles',
  }) async {
    if (shouldCopyInsteadOfShare()) {
      copyToClipboard(context, text, message: copiedMessage);
      return;
    }

    try {
      final result = await SharePlus.instance.share(
        ShareParams(text: text, subject: subject),
      );
      if (result.status == ShareResultStatus.unavailable && context.mounted) {
        copyToClipboard(context, text, message: copiedMessage);
      }
    } catch (_) {
      if (context.mounted) {
        copyToClipboard(context, text, message: copiedMessage);
      }
    }
  }

  static void copyToClipboard(
    BuildContext context,
    String text, {
    String message = 'Enlace copiado al portapapeles',
  }) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(
              Icons.check_circle_outline,
              color: Colors.white,
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}
