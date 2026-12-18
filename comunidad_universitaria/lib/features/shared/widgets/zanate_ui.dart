import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../core/constants/zanate_colors.dart';

/// Barra de acento amarilla característica del lenguaje visual Zanate.
class ZanateAccentBar extends StatelessWidget {
  final double width;
  final double height;
  final Color color;

  const ZanateAccentBar({
    super.key,
    this.width = 44,
    this.height = 4,
    this.color = ZanateColors.zanateEyeYellow,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(height / 2),
      ),
    );
  }
}

/// Encabezado móvil estandarizado de 58px con soporte para kicker, título y acciones.
class ZanatePageHeader extends StatelessWidget {
  final String title;
  final String? kicker;
  final String? subtitle;
  final Widget? leading;
  final VoidCallback? onBack;
  final String backTooltip;
  final List<Widget>? trailing;
  final bool centerTitle;
  final double height;
  final bool safeAreaTop;

  const ZanatePageHeader({
    super.key,
    required this.title,
    this.kicker,
    this.subtitle,
    this.leading,
    this.onBack,
    this.backTooltip = 'Volver',
    this.trailing,
    this.centerTitle = true,
    this.height = 58,
    this.safeAreaTop = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = ZanateColors.border(isDark);
    final textPrimary = ZanateColors.textPrimary(isDark);
    final textMuted = ZanateColors.textMuted(isDark);

    final Widget? resolvedLeading =
        leading ??
        (onBack != null
            ? IconButton(
                onPressed: onBack,
                tooltip: backTooltip,
                icon: Icon(
                  PhosphorIconsBold.caretLeft,
                  size: 22,
                  color: textPrimary,
                ),
                style: IconButton.styleFrom(
                  backgroundColor: ZanateColors.pill(isDark),
                  fixedSize: const Size(38, 38),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                    side: BorderSide(color: borderColor, width: 0.8),
                  ),
                ),
              )
            : null);

    final bool hasTrailing = trailing != null && trailing!.isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: ZanateColors.card(isDark),
        border: Border(
          bottom: BorderSide(color: borderColor, width: 1),
        ),
      ),
      child: SafeArea(
        top: safeAreaTop,
        bottom: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: height),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                if (resolvedLeading != null)
                  resolvedLeading
                else if (centerTitle && hasTrailing)
                  const SizedBox(width: 40),
                if (resolvedLeading != null) const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: centerTitle
                        ? CrossAxisAlignment.center
                        : CrossAxisAlignment.start,
                    children: [
                      if (kicker != null && kicker!.isNotEmpty)
                        Text(
                          kicker!.toUpperCase(),
                          textAlign: centerTitle
                              ? TextAlign.center
                              : TextAlign.start,
                          style: GoogleFonts.inter(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                            color: textMuted,
                          ),
                        ),
                      Text(
                        title,
                        textAlign: centerTitle
                            ? TextAlign.center
                            : TextAlign.start,
                        style: GoogleFonts.outfit(
                          fontSize: 17.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                          height: 1.15,
                          color: textPrimary,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty)
                        Text(
                          subtitle!,
                          textAlign: centerTitle
                              ? TextAlign.center
                              : TextAlign.start,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: ZanateColors.textSecondary(isDark),
                          ),
                        ),
                    ],
                  ),
                ),
                if (hasTrailing) ...[
                  const SizedBox(width: 8),
                  Row(mainAxisSize: MainAxisSize.min, children: trailing!),
                ] else if (centerTitle && resolvedLeading != null)
                  const SizedBox(width: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Construye un [InputDecoration] consistente con el lenguaje Zanate en claro y oscuro.
InputDecoration zanateInputDecoration({
  required bool isDark,
  String? labelText,
  String? hintText,
  String? helperText,
  String? errorText,
  Widget? prefixIcon,
  Widget? suffixIcon,
  EdgeInsetsGeometry? contentPadding,
  Color? fillColor,
  double borderRadius = 14,
}) {
  final borderColor = ZanateColors.border(isDark);
  final focusColor = ZanateColors.focusBorder(isDark);
  final errorColor = isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
  final muted = ZanateColors.textMuted(isDark);

  OutlineInputBorder outline(Color color, [double width = 1.0]) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(borderRadius),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    helperText: helperText,
    errorText: errorText,
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    filled: true,
    fillColor: fillColor ?? ZanateColors.surface(isDark),
    labelStyle: TextStyle(
      color: ZanateColors.textSecondary(isDark),
      fontSize: 13.5,
    ),
    hintStyle: TextStyle(color: muted, fontSize: 14),
    helperStyle: TextStyle(color: muted, fontSize: 12),
    errorStyle: TextStyle(color: errorColor, fontSize: 12),
    contentPadding:
        contentPadding ??
        const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    border: outline(borderColor),
    enabledBorder: outline(borderColor),
    focusedBorder: outline(focusColor, 1.6),
    errorBorder: outline(errorColor, 1.2),
    focusedErrorBorder: outline(errorColor, 1.6),
  );
}

/// Ícono oficial "G" de Google en 4 colores vectoriales.
class ZanateGoogleIcon extends StatelessWidget {
  final double size;

  const ZanateGoogleIcon({super.key, this.size = 20});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _ZanateGooglePainter()),
    );
  }
}

class _ZanateGooglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final strokeWidth = size.width * 0.21;
    final radius = size.width * 0.37;
    final arcRect = Rect.fromCircle(center: center, radius: radius);

    Paint arcPaint(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;

    const deg = math.pi / 180;

    canvas.drawArc(
      arcRect,
      -150 * deg,
      110 * deg,
      false,
      arcPaint(const Color(0xFFEA4335)),
    );
    canvas.drawArc(
      arcRect,
      147 * deg,
      65 * deg,
      false,
      arcPaint(const Color(0xFFFBBC05)),
    );
    canvas.drawArc(
      arcRect,
      44 * deg,
      105 * deg,
      false,
      arcPaint(const Color(0xFF34A853)),
    );

    const blueColor = Color(0xFF4285F4);
    canvas.drawArc(arcRect, -6 * deg, 52 * deg, false, arcPaint(blueColor));

    canvas.save();
    final outerClip = Path()
      ..addOval(
        Rect.fromCircle(center: center, radius: radius + strokeWidth / 2),
      );
    canvas.clipPath(outerClip);
    canvas.drawRect(
      Rect.fromLTRB(
        center.dx,
        center.dy - strokeWidth * 0.46,
        size.width,
        center.dy + strokeWidth * 0.46,
      ),
      Paint()..color = blueColor,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Opción para [ZanateSelectorField].
class ZanateSelectorOption<T> {
  final T value;
  final String label;

  const ZanateSelectorOption({required this.value, required this.label});
}

/// Selector sin bordes con altura fija para mostrar hasta 3 líneas de texto.
class ZanateSelectorField<T> extends StatelessWidget {
  final String labelText;
  final String? placeholder;
  final IconData prefixIcon;
  final T? value;
  final List<ZanateSelectorOption<T>> options;
  final ValueChanged<T> onChanged;
  final FormFieldValidator<T>? validator;

  const ZanateSelectorField({
    super.key,
    required this.labelText,
    this.placeholder,
    required this.prefixIcon,
    required this.value,
    required this.options,
    required this.onChanged,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = ZanateColors.textPrimary(isDark);
    final textSecondary = ZanateColors.textSecondary(isDark);
    final textMuted = ZanateColors.textMuted(isDark);

    String? selectedLabel;
    for (final opt in options) {
      if (opt.value == value) {
        selectedLabel = opt.label;
        break;
      }
    }

    return FormField<T>(
      initialValue: value,
      validator: validator,
      builder: (fieldState) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: ZanateColors.surface(isDark),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () async {
                  final picked = await showModalBottomSheet<T>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    backgroundColor: ZanateColors.card(isDark),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(20),
                      ),
                    ),
                    builder: (sheetContext) {
                      return ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight:
                              MediaQuery.sizeOf(sheetContext).height * 0.65,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                20,
                                18,
                                20,
                                10,
                              ),
                              child: Text(
                                labelText,
                                style: GoogleFonts.outfit(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: textPrimary,
                                ),
                              ),
                            ),
                            Flexible(
                              child: ListView.builder(
                                shrinkWrap: true,
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  0,
                                  12,
                                  16,
                                ),
                                itemCount: options.length,
                                itemBuilder: (ctx, idx) {
                                  final option = options[idx];
                                  final isSelected = option.value == value;
                                  return ListTile(
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    tileColor: isSelected
                                        ? ZanateColors.zanateEyeYellow
                                              .withValues(alpha: 0.18)
                                        : null,
                                    title: Text(
                                      option.label,
                                      style: TextStyle(
                                        fontSize: 14,
                                        height: 1.3,
                                        fontWeight: isSelected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: textPrimary,
                                      ),
                                    ),
                                    trailing: isSelected
                                        ? Icon(
                                            PhosphorIconsBold.check,
                                            size: 18,
                                            color: textPrimary,
                                          )
                                        : null,
                                    onTap: () => Navigator.of(
                                      sheetContext,
                                    ).pop(option.value),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                  if (picked != null) {
                    fieldState.didChange(picked);
                    onChanged(picked);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          prefixIcon,
                          size: 20,
                          color: textSecondary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              labelText,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: ZanateColors.focusBorder(isDark),
                              ),
                            ),
                            const SizedBox(height: 4),
                            SizedBox(
                              height: 54,
                              child: Align(
                                alignment: Alignment.topLeft,
                                child: Text(
                                  selectedLabel ?? placeholder ?? '',
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    height: 1.3,
                                    color: selectedLabel != null
                                        ? textPrimary
                                        : textMuted,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(top: 18),
                        child: Icon(
                          PhosphorIconsRegular.caretDown,
                          size: 18,
                          color: textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (fieldState.hasError)
              Padding(
                padding: const EdgeInsets.only(left: 14, top: 6),
                child: Text(
                  fieldState.errorText!,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark
                        ? const Color(0xFFF87171)
                        : const Color(0xFFEF4444),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
