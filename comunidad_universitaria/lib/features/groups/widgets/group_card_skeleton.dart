import 'package:flutter/material.dart';
import '../../../core/constants/zanate_colors.dart';
import '../../shared/widgets/skeleton_widgets.dart';

/// Esqueleto de carga que replica la estructura visual de `GroupCard`.
class GroupCardSkeleton extends StatelessWidget {
  final bool showImage;

  const GroupCardSkeleton({
    super.key,
    this.showImage = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: ZanateColors.bg(isDark),
        border: Border(
          bottom: BorderSide(
            color: ZanateColors.border(isDark),
            width: 0.8,
          ),
        ),
      ),
      child: ZanateShimmer(
        child: Padding(
          padding: EdgeInsets.only(top: showImage ? 0 : 14, bottom: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showImage) ...[
                const SkeletonBox(
                  width: double.infinity,
                  height: 180,
                  borderRadius: BorderRadius.zero,
                ),
              ] else ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Cabecera con avatar e ícono
                      Row(
                        children: [
                          const SkeletonCircle(size: 34),
                          const SizedBox(width: 10),
                          const SkeletonBox(width: 118, height: 13),
                          const Spacer(),
                          SkeletonBox(
                            width: 24,
                            height: 18,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Título del grupo + plataforma/categoría
                      const FractionallySizedBox(
                        widthFactor: 0.72,
                        child: SkeletonBox(height: 17),
                      ),
                      const SizedBox(height: 6),
                      SkeletonBox(
                        width: 110,
                        height: 20,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ],
                  ),
                ),
              ],

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 10),
                    // Descripción corta
                    const SkeletonBox(width: double.infinity, height: 12),
                    const SizedBox(height: 6),
                    const FractionallySizedBox(
                      widthFactor: 0.82,
                      child: SkeletonBox(height: 12),
                    ),
                    const SizedBox(height: 14),

                    // Barra inferior de acciones y botón de unirse
                    Row(
                      children: [
                        SkeletonBox(
                          width: 52,
                          height: 30,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        const SizedBox(width: 10),
                        SkeletonBox(
                          width: 34,
                          height: 30,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        const Spacer(),
                        SkeletonBox(
                          width: 96,
                          height: 34,
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
