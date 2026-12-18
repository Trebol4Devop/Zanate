import 'package:flutter/material.dart';
import 'zanate_images.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../core/constants/zanate_colors.dart';
import 'skeleton_widgets.dart';

class ImageViewerDialog extends StatelessWidget {
  final String imageUrl;
  final String? title;

  const ImageViewerDialog({super.key, required this.imageUrl, this.title});

  static void show(
    BuildContext context, {
    required String imageUrl,
    String? title,
  }) {
    if (imageUrl.trim().isEmpty) return;
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.85),
      builder: (ctx) => ImageViewerDialog(imageUrl: imageUrl, title: title),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(side: BorderSide.none),
      insetPadding: EdgeInsets.zero,
      child: SafeArea(
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Pinch-to-zoom interactive viewer
            Positioned.fill(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 4.0,
                child: Center(
                  child: ZanateNetworkImage(
                    imageUrl,
                    logicalWidth: MediaQuery.sizeOf(context).width * 2,
                    maxPhysicalExtent: 2048,
                    fit: BoxFit.contain,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return const ZanateShimmer(
                        child: SkeletonBox(
                          width: 280,
                          height: 280,
                          borderRadius: BorderRadius.zero,
                        ),
                      );
                    },
                    errorBuilder: (context, error, stackTrace) => Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: ZanateColors.darkSurface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(
                            PhosphorIconsRegular.imageBroken,
                            color: ZanateColors.zanateEyeYellow,
                            size: 48,
                          ),
                          SizedBox(height: 12),
                          Text(
                            'No se pudo cargar la imagen',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'El enlace es inválido o no está disponible.',
                            style: TextStyle(color: Colors.grey, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Close button (Top Right)
            Positioned(
              top: 12,
              right: 12,
              child: Material(
                color: Colors.black.withValues(alpha: 0.6),
                shape: const CircleBorder(),
                child: IconButton(
                  icon: const Icon(PhosphorIconsRegular.x, color: Colors.white),
                  tooltip: 'Cerrar visor',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
