import 'package:flutter/material.dart';
import '../../../core/constants/zanate_colors.dart';
import '../../shared/widgets/skeleton_widgets.dart';

/// Esqueleto de carga que replica la estructura visual de `MarketplaceCard`.
class MarketplaceCardSkeleton extends StatelessWidget {
  const MarketplaceCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: ZanateColors.card(isDark),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: ZanateColors.border(isDark),
          width: 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: ZanateShimmer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Bloque superior de imagen (185 px) + badges de categoría y precio
            Stack(
              children: [
                const SkeletonBox(
                  width: double.infinity,
                  height: 185,
                  borderRadius: BorderRadius.zero,
                ),
                Positioned(
                  top: 10,
                  left: 10,
                  child: SkeletonBox(
                    width: 84,
                    height: 24,
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                Positioned(
                  top: 10,
                  right: 10,
                  child: SkeletonBox(
                    width: 62,
                    height: 26,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ],
            ),

            // Cuerpo de contenido
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Autor y marca de tiempo
                  Row(
                    children: [
                      const SkeletonCircle(size: 16),
                      const SizedBox(width: 6),
                      const SkeletonBox(width: 110, height: 12),
                      const Spacer(),
                      const SkeletonBox(width: 42, height: 10),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Título del producto
                  const SkeletonBox(width: double.infinity, height: 16),
                  const SizedBox(height: 6),
                  const FractionallySizedBox(
                    widthFactor: 0.7,
                    child: SkeletonBox(height: 16),
                  ),
                  const SizedBox(height: 10),

                  // Badge / Ubicación
                  Row(
                    children: [
                      SkeletonBox(
                        width: 78,
                        height: 22,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      const SizedBox(width: 8),
                      const SkeletonBox(width: 96, height: 12),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Fila inferior de acciones
                  Row(
                    children: [
                      SkeletonBox(
                        width: 56,
                        height: 28,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      const SizedBox(width: 8),
                      SkeletonBox(
                        width: 32,
                        height: 28,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      const Spacer(),
                      SkeletonBox(
                        width: 88,
                        height: 30,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
