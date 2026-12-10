import 'package:flutter/material.dart';

const List<int> _cacheExtentBuckets = [
  96,
  128,
  192,
  256,
  384,
  512,
  768,
  1024,
  1280,
  1600,
  2048,
];

/// Calcula la dimensión física de decodificación (`cacheWidth` / `cacheHeight`)
/// cuantizada por escalones a partir de un tamaño lógico y `devicePixelRatio`,
/// acotada por [maxPhysicalExtent] para reutilizar claves de `ImageCache` y
/// evitar decodificar bitmaps sobredimensionados en RAM.
int? resolveImageCacheExtent(
  BuildContext context,
  double? logicalExtent, {
  int maxPhysicalExtent = 1600,
}) {
  if (logicalExtent == null ||
      !logicalExtent.isFinite ||
      logicalExtent <= 0) {
    return null;
  }
  final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
  final physical = (logicalExtent * dpr).round();
  if (physical <= 0) {
    return _cacheExtentBuckets.first.clamp(1, maxPhysicalExtent);
  }
  final capped = physical.clamp(1, maxPhysicalExtent);
  for (final bucket in _cacheExtentBuckets) {
    if (bucket >= capped) {
      return bucket.clamp(1, maxPhysicalExtent);
    }
  }
  return capped;
}

/// Convierte URLs completas de Giphy (`/giphy.gif`) a su variante ligera
/// (`/200w.gif`) para previsualizaciones en grillas o comentarios sin alterar
/// la URL original almacenada al seleccionar/enviar.
String giphyPreviewUrl(String rawUrl) {
  final uri = Uri.tryParse(rawUrl);
  if (uri == null || !uri.host.toLowerCase().contains('giphy.com')) {
    return rawUrl;
  }
  final path = uri.path;
  if (!path.endsWith('/giphy.gif')) {
    return rawUrl;
  }
  final updatedPath =
      '${path.substring(0, path.length - '/giphy.gif'.length)}/200w.gif';
  return uri.replace(path: updatedPath).toString();
}

/// Construye un [ImageProvider] de red envuelto en [ResizeImage] cuando se
/// conoce un ancho o alto lógico válido (útil para [DecorationImage]).
ImageProvider<Object> zanateResizedNetworkProvider(
  String url, {
  required BuildContext context,
  double? logicalWidth,
  double? logicalHeight,
  int maxPhysicalExtent = 1600,
  double scale = 1.0,
  Map<String, String>? headers,
}) {
  final cacheWidth = resolveImageCacheExtent(
    context,
    logicalWidth,
    maxPhysicalExtent: maxPhysicalExtent,
  );
  final cacheHeight = cacheWidth == null
      ? resolveImageCacheExtent(
          context,
          logicalHeight,
          maxPhysicalExtent: maxPhysicalExtent,
        )
      : null;

  return ResizeImage.resizeIfNeeded(
    cacheWidth,
    cacheHeight,
    NetworkImage(url, scale: scale, headers: headers),
  );
}

/// Envoltorio ligero sobre [Image.network] que limita automáticamente la
/// resolución de decodificación (`cacheWidth` o `cacheHeight`) al tamaño
/// renderizado multiplicado por `devicePixelRatio`.
class ZanateNetworkImage extends StatelessWidget {
  final String url;
  final double? width;
  final double? height;
  final double? logicalWidth;
  final double? logicalHeight;
  final int maxPhysicalExtent;
  final BoxFit? fit;
  final AlignmentGeometry alignment;
  final Color? color;
  final BlendMode? colorBlendMode;
  final FilterQuality filterQuality;
  final bool gaplessPlayback;
  final String? semanticLabel;
  final ImageLoadingBuilder? loadingBuilder;
  final ImageErrorWidgetBuilder? errorBuilder;
  final ImageFrameBuilder? frameBuilder;
  final Map<String, String>? headers;

  const ZanateNetworkImage(
    this.url, {
    super.key,
    this.width,
    this.height,
    this.logicalWidth,
    this.logicalHeight,
    this.maxPhysicalExtent = 1600,
    this.fit,
    this.alignment = Alignment.center,
    this.color,
    this.colorBlendMode,
    this.filterQuality = FilterQuality.low,
    this.gaplessPlayback = false,
    this.semanticLabel,
    this.loadingBuilder,
    this.errorBuilder,
    this.frameBuilder,
    this.headers,
  });

  Widget _buildImage(
    BuildContext context, {
    int? cacheWidth,
    int? cacheHeight,
  }) {
    return Image.network(
      url,
      width: width,
      height: height,
      fit: fit,
      alignment: alignment,
      color: color,
      colorBlendMode: colorBlendMode,
      filterQuality: filterQuality,
      gaplessPlayback: gaplessPlayback,
      semanticLabel: semanticLabel,
      loadingBuilder: loadingBuilder,
      errorBuilder: errorBuilder,
      frameBuilder: frameBuilder,
      headers: headers,
      cacheWidth: cacheWidth,
      cacheHeight: cacheHeight,
    );
  }

  @override
  Widget build(BuildContext context) {
    final explicitWidth =
        logicalWidth ?? (width != null && width!.isFinite ? width : null);
    final explicitHeight =
        logicalHeight ?? (height != null && height!.isFinite ? height : null);

    if (explicitWidth != null) {
      return _buildImage(
        context,
        cacheWidth: resolveImageCacheExtent(
          context,
          explicitWidth,
          maxPhysicalExtent: maxPhysicalExtent,
        ),
      );
    }

    if (explicitHeight != null) {
      return _buildImage(
        context,
        cacheHeight: resolveImageCacheExtent(
          context,
          explicitHeight,
          maxPhysicalExtent: maxPhysicalExtent,
        ),
      );
    }

    return LayoutBuilder(
      builder: (ctx, constraints) {
        final boundedWidth =
            constraints.hasBoundedWidth &&
                    constraints.maxWidth.isFinite &&
                    constraints.maxWidth > 0
                ? constraints.maxWidth
                : MediaQuery.sizeOf(ctx).width;
        return _buildImage(
          ctx,
          cacheWidth: resolveImageCacheExtent(
            ctx,
            boundedWidth,
            maxPhysicalExtent: maxPhysicalExtent,
          ),
        );
      },
    );
  }
}
