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

/// Esqueleto genérico de arranque para el router y la verificación de sesión.
class AppBootSkeleton extends StatelessWidget {
  const AppBootSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: ZanateColors.bg(isDark),
      body: SafeArea(
        child: ZanateShimmer(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Cabecera superior
                const Center(
                  child: SkeletonBox(
                    width: 110,
                    height: 24,
                    borderRadius: BorderRadius.all(Radius.circular(10)),
                  ),
                ),
                const SizedBox(height: 18),
                // Barra de filtros / pestañas
                Row(
                  children: const [
                    SkeletonBox(width: 72, height: 28, borderRadius: BorderRadius.all(Radius.circular(14))),
                    SizedBox(width: 8),
                    SkeletonBox(width: 84, height: 28, borderRadius: BorderRadius.all(Radius.circular(14))),
                    SizedBox(width: 8),
                    SkeletonBox(width: 68, height: 28, borderRadius: BorderRadius.all(Radius.circular(14))),
                  ],
                ),
                const SizedBox(height: 20),
                // Tarjetas de contenido
                Expanded(
                  child: ListView.separated(
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: 3,
                    separatorBuilder: (_, _) => const SizedBox(height: 18),
                    itemBuilder: (_, index) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: const [
                            SkeletonCircle(size: 34),
                            SizedBox(width: 10),
                            SkeletonBox(width: 120, height: 13),
                            Spacer(),
                            SkeletonBox(width: 48, height: 11),
                          ],
                        ),
                        const SizedBox(height: 10),
                        const FractionallySizedBox(
                          widthFactor: 0.78,
                          child: SkeletonBox(height: 15),
                        ),
                        const SizedBox(height: 8),
                        const SkeletonBox(width: double.infinity, height: 12),
                        const SizedBox(height: 6),
                        const FractionallySizedBox(
                          widthFactor: 0.66,
                          child: SkeletonBox(height: 12),
                        ),
                        if (index == 0) ...[
                          const SizedBox(height: 12),
                          const SkeletonBox(
                            width: double.infinity,
                            height: 148,
                            borderRadius: BorderRadius.all(Radius.circular(12)),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Esqueleto para campos de selección (ej. dropdown de carrera) mientras cargan.
class SkeletonFieldPlaceholder extends StatelessWidget {
  final double height;

  const SkeletonFieldPlaceholder({super.key, this.height = 52});

  @override
  Widget build(BuildContext context) {
    return ZanateShimmer(
      child: SkeletonBox(
        width: double.infinity,
        height: height,
        borderRadius: const BorderRadius.all(Radius.circular(14)),
      ),
    );
  }
}

/// Esqueleto para el detalle de un producto del marketplace.
class ProductDetailSkeleton extends StatelessWidget {
  const ProductDetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ZanateShimmer(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SkeletonBox(
                  width: double.infinity,
                  height: 300,
                  borderRadius: BorderRadius.zero,
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          SkeletonBox(width: 96, height: 26, borderRadius: BorderRadius.all(Radius.circular(10))),
                          Spacer(),
                          SkeletonBox(width: 72, height: 22, borderRadius: BorderRadius.all(Radius.circular(10))),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const FractionallySizedBox(
                        widthFactor: 0.82,
                        child: SkeletonBox(height: 20),
                      ),
                      const SizedBox(height: 8),
                      const FractionallySizedBox(
                        widthFactor: 0.54,
                        child: SkeletonBox(height: 16),
                      ),
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: ZanateColors.card(isDark),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Row(
                          children: [
                            SkeletonCircle(size: 42),
                            SizedBox(width: 12),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SkeletonBox(width: 132, height: 14),
                                SizedBox(height: 6),
                                SkeletonBox(width: 88, height: 11),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      const SkeletonBox(width: double.infinity, height: 13),
                      const SizedBox(height: 8),
                      const SkeletonBox(width: double.infinity, height: 13),
                      const SizedBox(height: 8),
                      const FractionallySizedBox(
                        widthFactor: 0.72,
                        child: SkeletonBox(height: 13),
                      ),
                      const SizedBox(height: 24),
                      const SkeletonBox(
                        width: double.infinity,
                        height: 46,
                        borderRadius: BorderRadius.all(Radius.circular(14)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Esqueleto para el perfil público de una tienda y su catálogo.
class StoreProfileSkeleton extends StatelessWidget {
  const StoreProfileSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ZanateShimmer(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SkeletonBox(
                  width: double.infinity,
                  height: 148,
                  borderRadius: BorderRadius.zero,
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          SkeletonCircle(size: 64),
                          SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SkeletonBox(width: 168, height: 18),
                                SizedBox(height: 8),
                                SkeletonBox(width: 112, height: 12),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const SkeletonBox(width: double.infinity, height: 12),
                      const SizedBox(height: 6),
                      const FractionallySizedBox(
                        widthFactor: 0.7,
                        child: SkeletonBox(height: 12),
                      ),
                      const SizedBox(height: 20),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 0.78,
                        ),
                        itemCount: 4,
                        itemBuilder: (_, _) => const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: SkeletonBox(
                                width: double.infinity,
                                height: double.infinity,
                                borderRadius:
                                    BorderRadius.all(Radius.circular(12)),
                              ),
                            ),
                            SizedBox(height: 8),
                            SkeletonBox(width: 110, height: 13),
                            SizedBox(height: 6),
                            SkeletonBox(width: 64, height: 12),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Esqueleto para la pantalla de Mis Ventas e Inventario.
class MySalesSkeleton extends StatelessWidget {
  const MySalesSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ZanateShimmer(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const MetricsSectionSkeleton(),
                const SizedBox(height: 20),
                const SkeletonBox(width: 150, height: 16),
                const SizedBox(height: 12),
                ...List.generate(
                  4,
                  (_) => const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Row(
                      children: [
                        SkeletonBox(
                          width: 68,
                          height: 68,
                          borderRadius: BorderRadius.all(Radius.circular(12)),
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SkeletonBox(width: 160, height: 14),
                              SizedBox(height: 8),
                              SkeletonBox(width: 84, height: 12),
                              SizedBox(height: 6),
                              SkeletonBox(width: 112, height: 11),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Esqueleto compacto para el bloque de métricas en Mis Ventas.
class MetricsSectionSkeleton extends StatelessWidget {
  const MetricsSectionSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const ZanateShimmer(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: SkeletonBox(
                height: 76,
                borderRadius: BorderRadius.all(Radius.circular(14)),
              ),
            ),
            SizedBox(width: 10),
            Expanded(
              child: SkeletonBox(
                height: 76,
                borderRadius: BorderRadius.all(Radius.circular(14)),
              ),
            ),
            SizedBox(width: 10),
            Expanded(
              child: SkeletonBox(
                height: 76,
                borderRadius: BorderRadius.all(Radius.circular(14)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Esqueleto para la hoja/modal de planes de Marketplace.
class PlansSheetSkeleton extends StatelessWidget {
  const PlansSheetSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ZanateShimmer(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SkeletonBox(width: 180, height: 20),
            const SizedBox(height: 8),
            const FractionallySizedBox(
              widthFactor: 0.78,
              child: SkeletonBox(height: 13),
            ),
            const SizedBox(height: 20),
            ...List.generate(
              3,
              (_) => const Padding(
                padding: EdgeInsets.only(bottom: 14),
                child: SkeletonBox(
                  width: double.infinity,
                  height: 120,
                  borderRadius: BorderRadius.all(Radius.circular(16)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Esqueleto para la pantalla de Perfil y Ajustes.
class ProfileScreenSkeleton extends StatelessWidget {
  const ProfileScreenSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ZanateShimmer(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      SkeletonCircle(size: 64),
                      SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SkeletonBox(width: 148, height: 18),
                            SizedBox(height: 8),
                            SkeletonBox(width: 196, height: 13),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  ...List.generate(
                    5,
                    (_) => const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: SkeletonBox(
                        width: double.infinity,
                        height: 54,
                        borderRadius: BorderRadius.all(Radius.circular(14)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Esqueleto para la pantalla de configuración inicial de perfil.
class ProfileSetupSkeleton extends StatelessWidget {
  const ProfileSetupSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: ZanateColors.bg(isDark),
      body: SafeArea(
        child: ZanateShimmer(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: const Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SkeletonCircle(size: 72),
                    SizedBox(height: 20),
                    SkeletonBox(width: 210, height: 22),
                    SizedBox(height: 10),
                    SkeletonBox(width: 260, height: 13),
                    SizedBox(height: 28),
                    SkeletonBox(
                      width: double.infinity,
                      height: 50,
                      borderRadius: BorderRadius.all(Radius.circular(14)),
                    ),
                    SizedBox(height: 16),
                    SkeletonBox(
                      width: double.infinity,
                      height: 48,
                      borderRadius: BorderRadius.all(Radius.circular(14)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Esqueleto para el contenedor del Mapa del Campus mientras carga.
class CampusMapSkeleton extends StatelessWidget {
  const CampusMapSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const ZanateShimmer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          SkeletonBox(
            width: double.infinity,
            height: double.infinity,
            borderRadius: BorderRadius.zero,
          ),
          Positioned(
            top: 16,
            left: 16,
            right: 16,
            child: SkeletonBox(
              width: double.infinity,
              height: 44,
              borderRadius: BorderRadius.all(Radius.circular(14)),
            ),
          ),
          Positioned(
            bottom: 24,
            right: 16,
            child: Column(
              children: [
                SkeletonCircle(size: 42),
                SizedBox(height: 10),
                SkeletonCircle(size: 42),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Esqueleto para la lista de elementos dentro de la sección "Mi Actividad".
class UserActivitySkeleton extends StatelessWidget {
  const UserActivitySkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ZanateShimmer(
      child: ListView.separated(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        itemCount: 3,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, _) => Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: ZanateColors.surface(isDark),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Row(
            children: [
              SkeletonBox(
                width: 44,
                height: 44,
                borderRadius: BorderRadius.all(Radius.circular(10)),
              ),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FractionallySizedBox(
                      widthFactor: 0.72,
                      child: SkeletonBox(height: 14),
                    ),
                    SizedBox(height: 8),
                    FractionallySizedBox(
                      widthFactor: 0.48,
                      child: SkeletonBox(height: 11),
                    ),
                  ],
                ),
              ),
              SizedBox(width: 8),
              SkeletonBox(
                width: 24,
                height: 20,
                borderRadius: BorderRadius.all(Radius.circular(6)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
