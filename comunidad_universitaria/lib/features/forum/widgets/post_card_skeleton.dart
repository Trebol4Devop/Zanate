import 'package:flutter/material.dart';
import '../../../core/constants/zanate_colors.dart';
import '../../shared/widgets/skeleton_widgets.dart';

/// Esqueleto de carga que replica la estructura visual de `PostCard`.
class PostCardSkeleton extends StatelessWidget {
  final bool showMedia;

  const PostCardSkeleton({
    super.key,
    this.showMedia = false,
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
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Cabecera: avatar circular, alias y categoría
              Row(
                children: [
                  const SkeletonCircle(size: 34),
                  const SizedBox(width: 10),
                  const SkeletonBox(width: 112, height: 13),
                  const SizedBox(width: 8),
                  const SkeletonBox(width: 68, height: 11),
                  const Spacer(),
                  SkeletonBox(
                    width: 24,
                    height: 18,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Título y líneas de texto (2 a 3 líneas)
              const FractionallySizedBox(
                widthFactor: 0.78,
                child: SkeletonBox(height: 16),
              ),
              const SizedBox(height: 8),
              const SkeletonBox(width: double.infinity, height: 13),
              const SizedBox(height: 6),
              const FractionallySizedBox(
                widthFactor: 0.9,
                child: SkeletonBox(height: 13),
              ),
              const SizedBox(height: 6),
              const FractionallySizedBox(
                widthFactor: 0.62,
                child: SkeletonBox(height: 13),
              ),

              if (showMedia) ...[
                const SizedBox(height: 12),
                SkeletonBox(
                  width: double.infinity,
                  height: 150,
                  borderRadius: BorderRadius.circular(12),
                ),
              ],

              const SizedBox(height: 14),

              // Barra inferior de reacciones / comentarios
              Row(
                children: [
                  SkeletonBox(
                    width: 48,
                    height: 24,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  const SizedBox(width: 16),
                  SkeletonBox(
                    width: 48,
                    height: 24,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  const SizedBox(width: 16),
                  SkeletonBox(
                    width: 36,
                    height: 24,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  const Spacer(),
                  SkeletonBox(
                    width: 28,
                    height: 24,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
