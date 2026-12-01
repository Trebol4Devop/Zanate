import 'package:flutter/material.dart';
import '../../../core/constants/zanate_colors.dart';

/// Animación shimmer personalizada sin dependencias externas.
///
/// Adapta automáticamente los colores del gradiente al brillo del tema actual
/// usando la paleta de [ZanateColors].
class ZanateShimmer extends StatefulWidget {
  final Widget child;
  final Duration period;

  const ZanateShimmer({
    super.key,
    required this.child,
    this.period = const Duration(milliseconds: 1400),
  });

  @override
  State<ZanateShimmer> createState() => _ZanateShimmerState();
}

class _ZanateShimmerState extends State<ZanateShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.period)
      ..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = isDark
        ? ZanateColors.darkSurfaceSubtle
        : ZanateColors.subtleBorder;
    final highlightColor = isDark
        ? ZanateColors.darkBorder
        : ZanateColors.surfaceBg;

    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final slide = _controller.value * 2 - 0.5;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [baseColor, highlightColor, baseColor],
              stops: const [0.1, 0.5, 0.9],
              transform: _SlidingGradientTransform(slide),
            ).createShader(bounds);
          },
          child: child,
        );
      },
    );
  }
}

class _SlidingGradientTransform extends GradientTransform {
  final double slidePercent;

  const _SlidingGradientTransform(this.slidePercent);

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    return Matrix4.translationValues(bounds.width * slidePercent, 0.0, 0.0);
  }
}

/// Bloque rectangular reutilizable para esqueletos de carga.
class SkeletonBox extends StatelessWidget {
  final double? width;
  final double height;
  final BorderRadiusGeometry borderRadius;

  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = const BorderRadius.all(Radius.circular(8)),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: ZanateColors.pill(isDark),
        borderRadius: borderRadius,
      ),
    );
  }
}

/// Círculo reutilizable para esqueletos de avatares o íconos circulares.
class SkeletonCircle extends StatelessWidget {
  final double size;

  const SkeletonCircle({super.key, this.size = 34});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: ZanateColors.pill(isDark),
        shape: BoxShape.circle,
      ),
    );
  }
}
