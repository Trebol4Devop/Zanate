import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../core/constants/categories.dart';
import '../../../core/constants/zanate_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/utils/url_utils.dart';

class RulesScreen extends StatelessWidget {
  const RulesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = ZanateColors.textPrimary(isDark);
    final textSecondary = ZanateColors.textSecondary(isDark);
    final surfaceColor = ZanateColors.surface(isDark);

    return Scaffold(
      backgroundColor: ZanateColors.bg(isDark),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Container(
              height: 58,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              color: ZanateColors.card(isDark),
              child: Row(
                children: [
                  if (canPop)
                    IconButton(
                      icon: Icon(
                        PhosphorIconsBold.caretLeft,
                        size: 22,
                        color: textPrimary,
                      ),
                      tooltip: 'Regresar',
                      onPressed: () => Navigator.of(context).pop(),
                    )
                  else
                    const SizedBox(width: 48),
                  Expanded(
                    child: Text(
                      'Normas y Descargo',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.outfit(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w700,
                        color: textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                child: MaxWidthContainer(
                  maxWidth: 720,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 20,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Reglas del Foro y Grupos
                      Text(
                        'Convivencia',
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          letterSpacing: -0.2,
                          color: textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),

                      _buildRuleTile(
                        isDark: isDark,
                        number: '1',
                        title: 'Respeto mutuo',
                        description:
                            'Prohibido el acoso, faltas de respeto, discriminación o difamación entre compañeros o catedráticos.',
                      ),
                      _buildRuleTile(
                        isDark: isDark,
                        number: '2',
                        title: 'Enlaces limpios',
                        description:
                            'Comparte solo enlaces legítimos de grupos académicos. Sin acortadores con publicidad ni enlaces maliciosos.',
                      ),
                      _buildRuleTile(
                        isDark: isDark,
                        number: '3',
                        title: 'Sin fraude académico',
                        description:
                            'No se permite venta de exámenes, parciales filtrados ni suplantación.',
                      ),
                      _buildRuleTile(
                        isDark: isDark,
                        number: '4',
                        title: 'Privacidad y seudónimos',
                        description:
                            'Usa tu alias estudiantil. No publiques teléfonos privados, DPI ni direcciones personales.',
                      ),

                      const SizedBox(height: 18),

                      // Reglas del Marketplace
                      Text(
                        'Marketplace',
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          letterSpacing: -0.2,
                          color: textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),

                      _buildRuleTile(
                        isDark: isDark,
                        number: '5',
                        title: 'Trato directo',
                        description:
                            'La plataforma no intermedia pagos ni cobra comisiones. Toda compraventa es directa entre estudiantes.',
                      ),
                      _buildRuleTile(
                        isDark: isDark,
                        number: '6',
                        title: 'Artículos prohibidos',
                        description:
                            'Prohibido publicar alcohol, sustancias ilícitas, medicamentos con receta o armas.',
                      ),
                      _buildRuleTile(
                        isDark: isDark,
                        number: '7',
                        title: 'Entregas seguras',
                        description:
                            'Coordina entregas en áreas comunes y transitadas del campus durante horario diurno.',
                      ),

                      const SizedBox(height: 18),

                      Text(
                        'Legal',
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          letterSpacing: -0.2,
                          color: textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),

                      _buildExpandableCard(
                        isDark: isDark,
                        icon: PhosphorIconsRegular.info,
                        title: 'Descargo de responsabilidad',
                        child: Text(
                          'Zanate es una iniciativa estudiantil independiente y sin fines de lucro. No representa a las autoridades de la Universidad de San Carlos de Guatemala.\n\nLos administradores no son responsables de acuerdos o contenidos en enlaces de terceros.',
                          style: TextStyle(
                            color: textSecondary,
                            fontSize: 12.5,
                            height: 1.45,
                          ),
                        ),
                      ),

                      const SizedBox(height: 10),

                      _buildExpandableCard(
                        isDark: isDark,
                        icon: PhosphorIconsRegular.scales,
                        title: 'Cumplimiento legal y privacidad',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLegalBullet(
                              isDark: isDark,
                              boldPrefix: 'Art. 3:',
                              text:
                                  ' el proveedor no edita transmisiones ajenas; solo aprueba u oculta.',
                            ),
                            const SizedBox(height: 8),
                            _buildLegalBullet(
                              isDark: isDark,
                              boldPrefix: 'Art. 12/13/14/16:',
                              text:
                                  ' suplantación, acceso ilícito, fraude y amenazas están prohibidos.',
                            ),
                            const SizedBox(height: 8),
                            _buildLegalBullet(
                              isDark: isDark,
                              boldPrefix: 'Art. 20/21:',
                              text:
                                  ' retención de evidencia hasta 90 días y congelamiento legal.',
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 22),

                      // Portales Oficiales de la USAC
                      Text(
                        'Portales oficiales USAC',
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          letterSpacing: -0.2,
                          color: textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),

                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: USACConstants.facultades
                            .where((f) => f['id'] != 'todas')
                            .map(
                              (f) => ActionChip(
                                backgroundColor: surfaceColor,
                                side: BorderSide.none,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                avatar: Icon(
                                  PhosphorIconsRegular.arrowSquareOut,
                                  size: 15,
                                  color: textPrimary,
                                ),
                                label: Text(
                                  f['nombre'].toString(),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: textPrimary,
                                  ),
                                ),
                                onPressed: () => UrlUtils.openUrl(
                                  context,
                                  f['sitio'].toString(),
                                ),
                              ),
                            )
                            .toList(),
                      ),

                      const SizedBox(height: 40),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExpandableCard({
    required bool isDark,
    required IconData icon,
    required String title,
    required Widget child,
  }) {
    final textPrimary = ZanateColors.textPrimary(isDark);
    final textSecondary = ZanateColors.textSecondary(isDark);
    return Material(
      color: ZanateColors.surface(isDark),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: ThemeData(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          iconColor: textSecondary,
          collapsedIconColor: textSecondary,
          leading: Icon(icon, color: textSecondary, size: 19),
          title: Text(
            title,
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w600,
              color: textPrimary,
              fontSize: 14,
            ),
          ),
          children: [child],
        ),
      ),
    );
  }

  Widget _buildRuleTile({
    required bool isDark,
    required String number,
    required String title,
    required String description,
  }) {
    final textPrimary = ZanateColors.textPrimary(isDark);
    final textSecondary = ZanateColors.textSecondary(isDark);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: ZanateColors.surface(isDark),
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: Theme(
          data: ThemeData(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            childrenPadding: const EdgeInsets.fromLTRB(54, 0, 14, 14),
            iconColor: textSecondary,
            collapsedIconColor: textSecondary,
            leading: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: ZanateColors.ctaBg(isDark),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Text(
                  number,
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.w700,
                    color: ZanateColors.ctaFg(isDark),
                    fontSize: 12.5,
                  ),
                ),
              ),
            ),
            title: Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13.5,
                color: textPrimary,
              ),
            ),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  description,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLegalBullet({
    required bool isDark,
    required String boldPrefix,
    required String text,
  }) {
    final textPrimary = ZanateColors.textPrimary(isDark);
    final textSecondary = ZanateColors.textSecondary(isDark);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: textSecondary,
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text.rich(
            TextSpan(
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: textSecondary,
              ),
              children: [
                TextSpan(
                  text: boldPrefix,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
                TextSpan(text: text),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
