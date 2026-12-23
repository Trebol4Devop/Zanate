import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/constants/zanate_colors.dart';

/// Envase minimalista con efecto líquido animado que se llena de abajo hacia arriba
/// conforme progresa la subida de una imagen o video.
class MediaUploadVessel extends StatefulWidget {
  final double progress;
  final String label;
  final double size;

  const MediaUploadVessel({
    super.key,
    required this.progress,
    required this.label,
    this.size = 92,
  });

  @override
  State<MediaUploadVessel> createState() => _MediaUploadVesselState();
}

class _MediaUploadVesselState extends State<MediaUploadVessel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _waveController;

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
  }

  @override
  void dispose() {
    _waveController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final clamped = widget.progress.clamp(0.0, 1.0);
    final vesselBg = ZanateColors.surface(isDark);
    final textPrimary = ZanateColors.textPrimary(isDark);
    final textSecondary = ZanateColors.textSecondary(isDark);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: clamped),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (context, animatedProgress, _) {
        final percent = (animatedProgress * 100).round();
        final textOverLiquid = animatedProgress >= 0.48;
        final percentColor = textOverLiquid
            ? ZanateColors.zanateBlack
            : textPrimary;

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(widget.size * 0.28),
                border: Border.all(
                  color: ZanateColors.zanateEyeYellow.withValues(alpha: 0.65),
                  width: 2,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(widget.size * 0.26),
                child: AnimatedBuilder(
                  animation: _waveController,
                  builder: (context, _) {
                    return CustomPaint(
                      painter: _LiquidVesselPainter(
                        progress: animatedProgress,
                        phase: _waveController.value * 2 * math.pi,
                        backgroundColor: vesselBg,
                        liquidColor: ZanateColors.zanateEyeYellow,
                        secondaryWaveColor: ZanateColors.zanateEyeYellow
                            .withValues(alpha: 0.45),
                      ),
                      child: Center(
                        child: Text(
                          '$percent%',
                          style: GoogleFonts.outfit(
                            fontSize: widget.size * 0.24,
                            fontWeight: FontWeight.w800,
                            color: percentColor,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              widget.label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: textSecondary,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _LiquidVesselPainter extends CustomPainter {
  final double progress;
  final double phase;
  final Color backgroundColor;
  final Color liquidColor;
  final Color secondaryWaveColor;

  _LiquidVesselPainter({
    required this.progress,
    required this.phase,
    required this.backgroundColor,
    required this.liquidColor,
    required this.secondaryWaveColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = backgroundColor;
    canvas.drawRect(Offset.zero & size, bgPaint);

    if (progress <= 0.0) return;

    final baseHeight = size.height * (1.0 - progress);
    final amplitude = progress >= 0.99 ? 0.0 : 4.5;

    final backWavePath = Path()..moveTo(0, size.height);
    for (double x = 0; x <= size.width; x += 2) {
      final y = baseHeight +
          math.sin((x / size.width) * 2 * math.pi - phase + 1.2) *
              (amplitude * 0.85);
      backWavePath.lineTo(x, y);
    }
    backWavePath
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(backWavePath, Paint()..color = secondaryWaveColor);

    final frontWavePath = Path()..moveTo(0, size.height);
    for (double x = 0; x <= size.width; x += 2) {
      final y = baseHeight +
          math.sin((x / size.width) * 2 * math.pi + phase) * amplitude;
      frontWavePath.lineTo(x, y);
    }
    frontWavePath
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(frontWavePath, Paint()..color = liquidColor);
  }

  @override
  bool shouldRepaint(covariant _LiquidVesselPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.phase != phase ||
        oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.liquidColor != liquidColor;
  }
}
