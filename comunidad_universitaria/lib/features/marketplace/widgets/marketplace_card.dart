import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../core/constants/categories.dart';
import '../../../core/constants/zanate_colors.dart';
import '../../../core/models/marketplace_item.dart';
import '../../../core/utils/time_utils.dart';
import '../../shared/widgets/image_viewer_dialog.dart';
import '../../shared/widgets/report_dialog.dart';
import '../../shared/widgets/zanate_images.dart';
import 'sponsored_content_controls.dart';

class MarketplaceCard extends StatefulWidget {
  final MarketplaceItem item;
  final VoidCallback onUpvote;
  final Function(String reason)? onReport;
  final Function(String newStatus)? onStatusChanged;
  final VoidCallback? onSponsoredHide;
  final VoidCallback? onShare;
  final bool isOwner;
  final VoidCallback? onTap;
  final VoidCallback? onOpenStore;
  final VoidCallback? onToggleBookmark;
  final VoidCallback? onShowPlans;
  final VoidCallback? onOpenMySales;

  const MarketplaceCard({
    super.key,
    required this.item,
    required this.onUpvote,
    this.onReport,
    this.onStatusChanged,
    this.onSponsoredHide,
    this.onShare,
    this.isOwner = false,
    this.onTap,
    this.onOpenStore,
    this.onToggleBookmark,
    this.onShowPlans,
    this.onOpenMySales,
  });

  @override
  State<MarketplaceCard> createState() => _MarketplaceCardState();
}

class _MarketplaceCardState extends State<MarketplaceCard> {
  int _currentImageIndex = 0;

  String _getSedeName(String sedeId) {
    final match = USACConstants.sedes.where((s) => s['id'] == sedeId);
    return match.isNotEmpty ? match.first['nombre'] ?? 'Sede' : 'Sede Central';
  }

  IconData _getCategoryIcon(String catId) {
    switch (catId) {
      case 'comida_postres':
        return PhosphorIconsRegular.cookie;
      case 'tutorias_academica':
        return PhosphorIconsRegular.graduationCap;
      case 'libros_materiales':
        return PhosphorIconsRegular.bookOpen;
      case 'servicios_estudiantiles':
        return PhosphorIconsRegular.paintBrush;
      default:
        return PhosphorIconsRegular.package;
    }
  }

  String _locationLabel(MarketplaceItem item) {
    if (item.buildingCode.isNotEmpty) {
      return item.buildingCode;
    }
    if (item.locationDetail.isNotEmpty) {
      return item.locationDetail;
    }
    return _getSedeName(item.sede);
  }

  Widget _buildCardImage(
    BuildContext context,
    MarketplaceItem item,
    String imgUrl,
    int index,
  ) {
    final image = ZanateNetworkImage(
      imgUrl,
      logicalHeight: 185,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Center(
          child: Icon(
            _getCategoryIcon(item.category),
            size: 40,
            color: ZanateColors.textMuted(isDark),
          ),
        );
      },
    );

    if (widget.onTap != null) {
      return image;
    }

    return InkWell(
      onTap: () => ImageViewerDialog.show(
        context,
        imageUrl: imgUrl,
        title: '${item.title} · ${index + 1}/${item.imageUrls.length}',
      ),
      child: image,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final item = widget.item;
    final textPrimary = ZanateColors.textPrimary(isDark);
    final textSecondary = ZanateColors.textSecondary(isDark);
    final textMuted = ZanateColors.textMuted(isDark);
    final sellerLabel =
        (item.sellerBusinessName != null &&
            item.sellerBusinessName!.trim().isNotEmpty)
        ? item.sellerBusinessName!.trim()
        : item.authorAlias;

    final cardWidget = Container(
      decoration: BoxDecoration(
        color: ZanateColors.card(isDark),
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.hardEdge,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Imagen principal limpia
          Stack(
            children: [
              Container(
                height: 185,
                width: double.infinity,
                color: ZanateColors.surface(isDark),
                child: item.imageUrls.length > 1
                    ? PageView.builder(
                        itemCount: item.imageUrls.length,
                        onPageChanged: (idx) =>
                            setState(() => _currentImageIndex = idx),
                        itemBuilder: (ctx, i) => _buildCardImage(
                          context,
                          item,
                          item.imageUrls[i],
                          i,
                        ),
                      )
                    : item.imageUrls.isNotEmpty
                    ? _buildCardImage(context, item, item.imageUrls.first, 0)
                    : Center(
                        child: Icon(
                          _getCategoryIcon(item.category),
                          size: 40,
                          color: textMuted,
                        ),
                      ),
              ),

              if (item.imageUrls.length > 1)
                Positioned(
                  top: 8,
                  left: 8,
                  child: Text(
                    '${_currentImageIndex + 1}/${item.imageUrls.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      shadows: [
                        Shadow(color: Colors.black87, blurRadius: 4),
                      ],
                    ),
                  ),
                ),

              if (item.isSold)
                Positioned.fill(
                  child: Container(
                    color: ZanateColors.bg(isDark).withValues(alpha: 0.68),
                    alignment: Alignment.center,
                    child: Text(
                      'VENDIDO',
                      style: TextStyle(
                        color: textPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                ),

              if (item.isReserved && !item.isSold)
                Positioned(
                  top: item.imageUrls.length > 1 ? 28 : 8,
                  left: 8,
                  child: Text(
                    'Reservado',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                      shadows: [
                        Shadow(color: Colors.black87, blurRadius: 4),
                      ],
                    ),
                  ),
                ),

              if (widget.onToggleBookmark != null)
                Positioned(
                  top: 4,
                  right: 4,
                  child: IconButton(
                    iconSize: 20,
                    padding: const EdgeInsets.all(6),
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.transparent,
                    ),
                    icon: PhosphorIcon(
                      item.isBookmarked
                          ? PhosphorIconsFill.bookmarkSimple
                          : PhosphorIconsRegular.bookmarkSimple,
                      color: item.isBookmarked
                          ? ZanateColors.zanateEyeYellow
                          : Colors.white,
                      shadows: const [
                        Shadow(color: Colors.black87, blurRadius: 4),
                      ],
                    ),
                    tooltip: item.isBookmarked ? 'Guardado' : 'Guardar',
                    onPressed: widget.onToggleBookmark,
                  ),
                ),

              if (item.isSponsored)
                Positioned(
                  bottom: 0,
                  left: 8,
                  right: 8,
                  child: SponsoredContentControls(
                    item: item,
                    onHide: widget.onSponsoredHide ?? () {},
                    onReport: widget.onReport ?? (_) {},
                    overImage: true,
                  ),
                ),
            ],
          ),

          // Cuerpo compacto (el detalle completo se abre al presionar la tarjeta)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Precio limpio + estado rápido
                Row(
                  children: [
                    Text(
                      item.isSold ? 'Vendido' : item.formattedPrice,
                      style: GoogleFonts.outfit(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: textPrimary,
                      ),
                    ),
                    if (item.sellerIsOnCampus && !item.isSold) ...[
                      const SizedBox(width: 8),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: Color(0xFF10B981),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'En campus',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: textMuted,
                        ),
                      ),
                    ],
                    const Spacer(),
                    Text(
                      TimeUtils.timeAgo(item.createdAt),
                      style: TextStyle(fontSize: 11, color: textMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 3),

                // Título breve
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                    height: 1.25,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 4),

                // Línea única de vendedor y ubicación
                InkWell(
                  onTap: widget.onOpenStore,
                  borderRadius: BorderRadius.circular(6),
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          sellerLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: textSecondary,
                          ),
                        ),
                      ),
                      if (item.isSellerVerified) ...[
                        const SizedBox(width: 4),
                        PhosphorIcon(
                          PhosphorIconsFill.sealCheck,
                          size: 14,
                          color: isDark
                              ? ZanateColors.zanateEyeYellow
                              : ZanateColors.zanateBlack,
                        ),
                      ],
                      Text(
                        ' · ${_locationLabel(item)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: textMuted),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 6),

                // Acciones minimalistas sin bordes ni fondos pesados
                Row(
                  children: [
                    InkWell(
                      onTap: widget.onUpvote,
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              item.isUpvotedByMe
                                  ? PhosphorIconsFill.thumbsUp
                                  : PhosphorIconsRegular.thumbsUp,
                              size: 15,
                              color: item.isUpvotedByMe
                                  ? ZanateColors.focusBorder(isDark)
                                  : textMuted,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${item.upvotes}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: item.isUpvotedByMe
                                    ? ZanateColors.focusBorder(isDark)
                                    : textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    if (widget.onShare != null) ...[
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: widget.onShare,
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                PhosphorIconsRegular.shareNetwork,
                                size: 15,
                                color: textMuted,
                              ),
                              if (item.sharesCount > 0) ...[
                                const SizedBox(width: 4),
                                Text(
                                  '${item.sharesCount}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: textSecondary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],

                    const Spacer(),

                    if (widget.onStatusChanged != null &&
                        (widget.isOwner || item.isMine))
                      PopupMenuButton<String>(
                        tooltip: 'Cambiar estado',
                        onSelected: (newStatus) =>
                            widget.onStatusChanged!(newStatus),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                item.status.toUpperCase(),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: textSecondary,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                PhosphorIconsRegular.caretDown,
                                size: 12,
                                color: textMuted,
                              ),
                            ],
                          ),
                        ),
                        itemBuilder: (ctx) => [
                          if (!item.isReserved && !item.isSold)
                            const PopupMenuItem(
                              value: 'reserved',
                              child: Text('Marcar como reservado'),
                            ),
                          if (item.isReserved)
                            const PopupMenuItem(
                              value: 'available',
                              child: Text('Marcar como disponible'),
                            ),
                          if (!item.isSold)
                            const PopupMenuItem(
                              value: 'sold',
                              child: Text('Marcar como vendido'),
                            ),
                          if (item.status != 'paused' && !item.isSold)
                            const PopupMenuItem(
                              value: 'paused',
                              child: Text('Pausar'),
                            ),
                          if (item.status == 'paused')
                            const PopupMenuItem(
                              value: 'available',
                              child: Text('Reanudar'),
                            ),
                        ],
                      ),

                    if (!item.isSponsored && widget.onReport != null)
                      PopupMenuButton<String>(
                        tooltip: 'Más opciones',
                        color: ZanateColors.card(isDark),
                        surfaceTintColor: Colors.transparent,
                        elevation: 2,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        icon: Icon(
                          PhosphorIconsRegular.dotsThreeVertical,
                          size: 18,
                          color: textMuted,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: 36,
                        ),
                        onSelected: (val) {
                          if (val == 'report' && widget.onReport != null) {
                            ReportDialog.show(
                              context,
                              title: 'Reportar publicación',
                              subtitle: item.title,
                              onSubmitted: widget.onReport!,
                            );
                          }
                        },
                        itemBuilder: (ctx) => [
                          const PopupMenuItem(
                            value: 'report',
                            height: 40,
                            child: Row(
                              children: [
                                Icon(
                                  PhosphorIconsRegular.flag,
                                  size: 16,
                                  color: Color(0xFFEF4444),
                                ),
                                SizedBox(width: 10),
                                Text(
                                  'Reportar',
                                  style: TextStyle(fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (widget.onTap != null) {
      return RepaintBoundary(
        child: InkWell(
          onTap: widget.onTap,
          child: cardWidget,
        ),
      );
    }
    return RepaintBoundary(child: cardWidget);
  }
}
