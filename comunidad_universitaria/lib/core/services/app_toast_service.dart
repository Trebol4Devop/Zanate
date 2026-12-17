import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:toastification/toastification.dart';

import '../constants/zanate_colors.dart';
import 'app_error_handler.dart';

enum AppToastVariant { success, error, warning, info }

/// Servicio centralizado de notificaciones temporales con `toastification`.
/// Respeta la paleta Zanate y el tema claro/oscuro activo sin colores estridentes.
class AppToastService {
  AppToastService._();

  static void show(
    BuildContext context, {
    required String title,
    String? description,
    AppToastVariant variant = AppToastVariant.info,
    Duration duration = const Duration(seconds: 4),
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final surfaceColor = ZanateColors.card(isDark);
    final borderColor = ZanateColors.border(isDark);
    final primaryText = scheme.onSurface;
    final secondaryText = scheme.onSurfaceVariant;

    final (ToastificationType type, Color accentColor, IconData iconData) =
        switch (variant) {
          AppToastVariant.success => (
            ToastificationType.success,
            isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D),
            PhosphorIconsFill.checkCircle,
          ),
          AppToastVariant.error => (
            ToastificationType.error,
            isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C),
            PhosphorIconsFill.xCircle,
          ),
          AppToastVariant.warning => (
            ToastificationType.warning,
            isDark ? ZanateColors.zanateEyeYellow : const Color(0xFFB45309),
            PhosphorIconsFill.warningCircle,
          ),
          AppToastVariant.info => (
            ToastificationType.info,
            isDark ? const Color(0xFF60A5FA) : ZanateColors.zanateAccent,
            PhosphorIconsFill.info,
          ),
        };

    toastification.show(
      context: context,
      type: type,
      style: ToastificationStyle.flat,
      alignment: Alignment.topCenter,
      autoCloseDuration: duration,
      backgroundColor: surfaceColor,
      foregroundColor: primaryText,
      primaryColor: accentColor,
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: borderColor, width: 1),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ],
      icon: PhosphorIcon(iconData, size: 20, color: accentColor),
      title: Text(
        title,
        style: GoogleFonts.outfit(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: primaryText,
        ),
      ),
      description: description != null && description.trim().isNotEmpty
          ? Text(
              description,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12.5,
                height: 1.35,
                color: secondaryText,
              ),
            )
          : null,
      showProgressBar: false,
      dragToClose: true,
      pauseOnHover: true,
      closeButton: ToastCloseButton(
        showType: CloseButtonShowType.always,
        buttonBuilder: (ctx, onClose) => IconButton(
          onPressed: onClose,
          icon: PhosphorIcon(
            PhosphorIconsRegular.x,
            size: 16,
            color: secondaryText,
          ),
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 28, height: 28),
          splashRadius: 16,
        ),
      ),
    );
  }

  static void showSuccess(
    BuildContext context, {
    required String title,
    String? description,
  }) => show(
    context,
    title: title,
    description: description,
    variant: AppToastVariant.success,
  );

  static void showWarning(
    BuildContext context, {
    required String title,
    String? description,
  }) => show(
    context,
    title: title,
    description: description,
    variant: AppToastVariant.warning,
  );

  static void showInfo(
    BuildContext context, {
    required String title,
    String? description,
  }) => show(
    context,
    title: title,
    description: description,
    variant: AppToastVariant.info,
  );

  static void showError(
    BuildContext context, {
    required String title,
    String? description,
  }) => show(
    context,
    title: title,
    description: description,
    variant: AppToastVariant.error,
    duration: const Duration(seconds: 5),
  );

  /// Traduce cualquier excepción con `AppErrorHandler` y la muestra como toast.
  static void showFromException(
    BuildContext context,
    Object error, [
    StackTrace? stackTrace,
    String? debugContext,
  ]) {
    final friendly = AppErrorHandler.handle(error, stackTrace, debugContext);
    showError(
      context,
      title: friendly.title,
      description: friendly.message,
    );
  }
}
