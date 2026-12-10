import 'dart:math' as math;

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
    return RepaintBoundary(
      child: _ZanateShimmerScope(
        animation: _controller,
        child: widget.child,
      ),
    );
  }
}

class _ZanateShimmerScope extends InheritedWidget {
  final Animation<double> animation;

  const _ZanateShimmerScope({
    required this.animation,
    required super.child,
  });

  static Animation<double>? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_ZanateShimmerScope>()
        ?.animation;
  }

  @override
  bool updateShouldNotify(covariant _ZanateShimmerScope oldWidget) {
    return animation != oldWidget.animation;
  }
}

BoxDecoration _buildShimmerDecoration({
  required bool isDark,
  required double progress,
  BorderRadiusGeometry? borderRadius,
  BoxShape shape = BoxShape.rectangle,
}) {
  final baseColor = isDark
      ? ZanateColors.darkSurfaceSubtle
      : ZanateColors.subtleBorder;
  final highlightColor = isDark
      ? ZanateColors.darkBorder
      : ZanateColors.surfaceBg;
  final pulse = 0.5 - 0.5 * math.cos(progress * 2 * math.pi);
  final color = Color.lerp(baseColor, highlightColor, pulse) ?? baseColor;

  return BoxDecoration(
    color: color,
    shape: shape,
    borderRadius: borderRadius,
  );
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
    final animation = _ZanateShimmerScope.maybeOf(context);
    if (animation == null) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: ZanateColors.pill(isDark),
          borderRadius: borderRadius,
        ),
      );
    }

    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        return SizedBox(
          width: width,
          height: height,
          child: DecoratedBox(
            decoration: _buildShimmerDecoration(
              isDark: isDark,
              progress: animation.value,
              borderRadius: borderRadius,
            ),
          ),
        );
      },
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
    final animation = _ZanateShimmerScope.maybeOf(context);
    if (animation == null) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: ZanateColors.pill(isDark),
          shape: BoxShape.circle,
        ),
      );
    }

    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        return SizedBox(
          width: size,
          height: size,
          child: DecoratedBox(
            decoration: _buildShimmerDecoration(
              isDark: isDark,
              progress: animation.value,
              shape: BoxShape.circle,
            ),
          ),
        );
      },
    );
  }
}
