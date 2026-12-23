import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/constants/zanate_colors.dart';
import '../../../core/services/profile_service.dart';

class TermsConsentModal extends StatefulWidget {
  final Future<void> Function()? onAcceptTerms;

  const TermsConsentModal({super.key, this.onAcceptTerms});

  /// Muestra el modal de consentimiento obligatorio de términos.
  /// No es descartable haciendo tap fuera de la barrera (barrierDismissible: false).
  static Future<bool> show(
    BuildContext context, {
    Future<void> Function()? onAcceptTerms,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => TermsConsentModal(onAcceptTerms: onAcceptTerms),
    );
    return result ?? false;
  }

  @override
  State<TermsConsentModal> createState() => _TermsConsentModalState();
}

class _TermsConsentModalState extends State<TermsConsentModal> {
  bool _accepted = false;
  bool _isSubmitting = false;

  Future<void> _handleAccept() async {
    if (!_accepted || _isSubmitting) return;

    setState(() => _isSubmitting = true);

    try {
      if (widget.onAcceptTerms != null) {
        await widget.onAcceptTerms!();
      } else {
        await ProfileService.acceptTerms();
      }

      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al aceptar los términos: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
        Navigator.of(context).pop(false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final titleColor = ZanateColors.textPrimary(isDark);
    final subtleColor = ZanateColors.textSecondary(isDark);

    return PopScope(
      canPop: !_isSubmitting,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        backgroundColor: ZanateColors.card(isDark),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540, maxHeight: 680),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Text(
                  'Términos y reglas',
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Versión ${ProfileService.termsVersion}',
                  style: TextStyle(fontSize: 12, color: subtleColor),
                ),
                const SizedBox(height: 14),

                // Scrollable Terms Content
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: ZanateColors.surface(isDark),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Scrollbar(
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildSectionTitle(
                              '1. Transmisiones y moderación · Art. 3',
                              isDark,
                            ),
                            const SizedBox(height: 4),
                            _buildSectionBody(
                              'La plataforma no edita el contenido ajeno; solo aprueba u oculta publicaciones que incumplan las normas.',
                              isDark,
                            ),
                            const SizedBox(height: 12),

                            _buildSectionTitle(
                              '2. Conductas prohibidas · Art. 12, 13, 14 y 16',
                              isDark,
                            ),
                            const SizedBox(height: 4),
                            _buildSectionBody(
                              'Prohibida la suplantación de identidad, acceso ilícito, fraude, amenazas, hostigamiento y divulgación de datos privados.',
                              isDark,
                            ),
                            const SizedBox(height: 12),

                            _buildSectionTitle(
                              '3. Retención de evidencia · Art. 20 y 21',
                              isDark,
                            ),
                            const SizedBox(height: 4),
                            _buildSectionBody(
                              'Se conserva evidencia digital hasta 90 días ante incidentes de seguridad y se puede congelar contenido ante requerimientos legales.',
                              isDark,
                            ),
                            const SizedBox(height: 12),

                            _buildSectionTitle(
                              '4. Privacidad del carné',
                              isDark,
                            ),
                            const SizedBox(height: 4),
                            _buildSectionBody(
                              'Tu número de carné se protege de forma irreversible y nunca se guarda en texto plano ni es visible para terceros.',
                              isDark,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Checkbox
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  activeColor: ZanateColors.ctaBg(isDark),
                  checkColor: ZanateColors.ctaFg(isDark),
                  value: _accepted,
                  onChanged: _isSubmitting
                      ? null
                      : (val) {
                          setState(() => _accepted = val ?? false);
                        },
                  title: Text(
                    'He leído y acepto los Términos y las Reglas de la Comunidad',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: titleColor,
                    ),
                  ),
                  controlAffinity: ListTileControlAffinity.leading,
                  dense: true,
                ),

                const SizedBox(height: 10),

                // Buttons
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: subtleColor,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _isSubmitting
                            ? null
                            : () => Navigator.of(context).pop(false),
                        child: const Text(
                          'Cancelar',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: ZanateColors.ctaBg(isDark),
                          foregroundColor: ZanateColors.ctaFg(isDark),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 12,
                          ),
                        ),
                        onPressed: (_accepted && !_isSubmitting)
                            ? _handleAccept
                            : null,
                        child: _isSubmitting
                            ? SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: ZanateColors.ctaFg(isDark),
                                ),
                              )
                            : const Text(
                                'Aceptar y continuar',
                                style: TextStyle(fontWeight: FontWeight.w700),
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

  Widget _buildSectionTitle(String title, bool isDark) {
    return Text(
      title,
      style: GoogleFonts.outfit(
        fontWeight: FontWeight.w700,
        fontSize: 13,
        color: ZanateColors.textPrimary(isDark),
      ),
    );
  }

  Widget _buildSectionBody(String text, bool isDark) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12,
        height: 1.45,
        color: ZanateColors.textSecondary(isDark),
      ),
    );
  }
}
