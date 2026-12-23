import 'package:flutter/material.dart';
import '../../shared/widgets/zanate_images.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../core/constants/zanate_colors.dart';
import '../../../core/models/marketplace_item.dart';
import '../../../core/utils/url_utils.dart';
import 'sponsored_content_controls.dart';

class SponsorCarousel extends StatelessWidget {
  final List<MarketplaceItem> sponsoredItems;
  final VoidCallback onRequestSponsor;
  final ValueChanged<MarketplaceItem> onHideSponsored;
  final Function(MarketplaceItem item, String reason) onReportSponsored;

  const SponsorCarousel({
    super.key,
    required this.sponsoredItems,
    required this.onRequestSponsor,
    required this.onHideSponsored,
    required this.onReportSponsored,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (sponsoredItems.isEmpty) {
      // Prompt banner to invite sponsors
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: ZanateColors.card(isDark),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            PhosphorIcon(
              PhosphorIconsBold.megaphoneSimple,
              color: isDark
                  ? ZanateColors.zanateEyeYellow
                  : ZanateColors.zanateBlack,
              size: 22,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                'Patrocinadores',
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: isDark ? Colors.white : ZanateColors.zanateBlack,
                ),
              ),
            ),
            const SizedBox(width: 10),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isDark
                    ? ZanateColors.zanateEyeYellow
                    : ZanateColors.zanateBlack,
                foregroundColor:
                    isDark ? ZanateColors.zanateBlack : Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
              ),
              onPressed: onRequestSponsor,
              child: const Text(
                'Anunciarme',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < sponsoredItems.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _buildSponsoredCard(context, sponsoredItems[i], isDark, theme),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onRequestSponsor,
              icon: PhosphorIcon(
                PhosphorIconsRegular.plusCircle,
                size: 16,
                color: ZanateColors.textSecondary(isDark),
              ),
              label: Text(
                'Anunciarme aquí',
                style: TextStyle(
                  fontSize: 12,
                  color: ZanateColors.textSecondary(isDark),
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: TextButton.styleFrom(
                minimumSize: const Size(44, 40),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSponsoredCard(
    BuildContext context,
    MarketplaceItem item,
    bool isDark,
    ThemeData theme,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: ZanateColors.card(isDark),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 4, 4),
            child: SponsoredContentControls(
              item: item,
              onHide: () => onHideSponsored(item),
              onReport: (reason) => onReportSponsored(item, reason),
            ),
          ),

          // Sponsor details & multimedia
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (item.imageUrls.isNotEmpty) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 96,
                      height: 96,
                      color: ZanateColors.surface(isDark),
                      child: ZanateNetworkImage(
                        item.imageUrls.first,
                        logicalWidth: 96,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            PhosphorIcon(
                              PhosphorIconsRegular.storefront,
                              size: 32,
                              color: ZanateColors.textMuted(isDark),
                            ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (item.sellerBusinessName != null &&
                                item.sellerBusinessName!.trim().isNotEmpty)
                            ? item.sellerBusinessName!
                            : (item.normalizedSponsorBrandName ??
                                item.authorAlias),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: ZanateColors.textSecondary(isDark),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.title,
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: ZanateColors.textPrimary(isDark),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (item.buildingCode.isNotEmpty)
                            Text(
                              item.buildingCode,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: ZanateColors.textMuted(isDark),
                              ),
                            ),
                          if (item.videoUrl != null &&
                              item.videoUrl!.isNotEmpty)
                            TextButton.icon(
                              onPressed: () =>
                                  UrlUtils.openUrl(context, item.videoUrl!),
                              style: TextButton.styleFrom(
                                foregroundColor: ZanateColors.textPrimary(isDark),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              icon: const PhosphorIcon(
                                PhosphorIconsRegular.playCircle,
                                size: 15,
                              ),
                              label: const Text(
                                'Ver Video',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: ZanateColors.ctaBg(isDark),
                              foregroundColor: ZanateColors.ctaFg(isDark),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              minimumSize: const Size(0, 34),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              elevation: 0,
                            ),
                            icon: const Icon(
                              PhosphorIconsFill.whatsappLogo,
                              size: 14,
                            ),
                            label: const Text(
                              'Contactar por WhatsApp',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onPressed: () {
                              final contact =
                                  item.whatsappUrl ??
                                  item.instagramUrl ??
                                  item.messengerUrl ??
                                  item.telegramUrl ??
                                  item.videoUrl ??
                                  '';
                              UrlUtils.openUrl(context, contact);
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
