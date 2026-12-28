import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../shared/widgets/zanate_images.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/constants/categories.dart';
import '../../../core/constants/zanate_colors.dart';
import '../../../core/models/marketplace_item.dart';
import '../../../core/services/marketplace_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/utils/time_utils.dart';
import '../../../core/utils/url_utils.dart';
import '../marketplace_theme.dart';
import '../../shared/widgets/auth_modal.dart';
import '../../shared/widgets/image_viewer_dialog.dart';
import '../../shared/widgets/report_dialog.dart';
import 'store_profile_screen.dart';

class ProductDetailScreen extends StatefulWidget {
  final String itemId;
  final MarketplaceItem? initialItem;
  final List<MarketplaceItem>? initialSellerOtherItems;
  final List<MarketplaceItem>? initialRelatedItems;

  const ProductDetailScreen({
    super.key,
    required this.itemId,
    this.initialItem,
    this.initialSellerOtherItems,
    this.initialRelatedItems,
  });

  /// Tracks viewed item IDs in the current session to ensure debounce/once-per-session tracking.
  static final Set<String> _sessionViewedItemIds = {};

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  MarketplaceItem? _item;
  bool _isLoading = true;
  bool _hasError = false;
  String? _errorMessage;

  int _currentImageIndex = 0;
  late final PageController _imagePageController;
  List<MarketplaceItem> _sellerOtherItems = [];
  bool _isLoadingSellerItems = false;
  List<MarketplaceItem> _relatedItems = [];
  bool _isLoadingRelated = false;

  static bool _isPrioritySellerPlan(String planId) =>
      planId == 'pro_student' || planId == 'business_local';

  static List<MarketplaceItem> _applyRelatedTierRules(
    MarketplaceItem source,
    List<MarketplaceItem> candidates,
  ) {
    if (source.sellerPlanId == 'business_local') {
      return const [];
    }

    final filtered = candidates.where((rel) {
      if (rel.id == source.id) return false;
      if (source.sellerPlanId == 'pro_student') {
        return _isPrioritySellerPlan(rel.sellerPlanId);
      }
      return true;
    }).toList();

    if (source.sellerPlanId == 'free') {
      final priority = <MarketplaceItem>[];
      final regular = <MarketplaceItem>[];
      for (final rel in filtered) {
        if (_isPrioritySellerPlan(rel.sellerPlanId)) {
          priority.add(rel);
        } else {
          regular.add(rel);
        }
      }
      return [...priority, ...regular];
    }

    return filtered;
  }

  @override
  void initState() {
    super.initState();
    _imagePageController = PageController();
    _item = widget.initialItem;
    final hasInjectedSecondary =
        widget.initialSellerOtherItems != null ||
        widget.initialRelatedItems != null;
    if (widget.initialSellerOtherItems != null) {
      _sellerOtherItems = List<MarketplaceItem>.from(
        widget.initialSellerOtherItems!,
      );
    }
    if (widget.initialRelatedItems != null) {
      _relatedItems = _item != null
          ? _applyRelatedTierRules(_item!, widget.initialRelatedItems!)
          : List<MarketplaceItem>.from(widget.initialRelatedItems!);
    }
    if (_item != null) {
      _isLoading = false;
      if (!hasInjectedSecondary) {
        _trackViewOnce(_item!);
        _loadSecondaryData(_item!);
      }
    }
    if (!hasInjectedSecondary) {
      _loadDetail();
    }
  }

  @override
  void dispose() {
    _imagePageController.dispose();
    super.dispose();
  }

  void _trackViewOnce(MarketplaceItem item) {
    final currentUserId = SupabaseService.currentUserId;
    final isMyItem =
        item.isMine || (item.userId != null && item.userId == currentUserId);

    if (!isMyItem &&
        !ProductDetailScreen._sessionViewedItemIds.contains(item.id)) {
      ProductDetailScreen._sessionViewedItemIds.add(item.id);
      MarketplaceService.trackEvent(item.id, 'view');
    }
  }

  Future<void> _loadDetail() async {
    try {
      final detailed = await MarketplaceService.fetchItemDetail(widget.itemId);
      if (!mounted) return;

      if (detailed != null) {
        setState(() {
          _item = detailed;
          _isLoading = false;
          _hasError = false;
        });
        _trackViewOnce(detailed);
        _loadSecondaryData(detailed);
      } else if (_item == null) {
        setState(() {
          _isLoading = false;
          _hasError = true;
          _errorMessage = 'No pudimos cargar esta publicación.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      if (_item == null) {
        setState(() {
          _isLoading = false;
          _hasError = true;
          _errorMessage = 'No pudimos cargar esta publicación.';
        });
      }
    }
  }

  Future<void> _loadSecondaryData(MarketplaceItem item) async {
    // 1. Same seller catalog
    final publicId = item.sellerPublicId;
    if (publicId != null && publicId.isNotEmpty) {
      setState(() => _isLoadingSellerItems = true);
      try {
        final catalog = await MarketplaceService.fetchSellerCatalog(
          sellerPublicId: publicId,
          excludeItemId: item.id,
          limit: 6,
        );
        if (mounted) {
          setState(() {
            _sellerOtherItems = catalog;
            _isLoadingSellerItems = false;
          });
        }
      } catch (_) {
        if (mounted) setState(() => _isLoadingSellerItems = false);
      }
    }

    // 2. Related listings (unless competitor protection is active for business_local)
    final hideCompetitors = item.sellerPlanId == 'business_local';
    if (hideCompetitors) {
      if (mounted && _relatedItems.isNotEmpty) {
        setState(() => _relatedItems = []);
      }
    } else {
      setState(() => _isLoadingRelated = true);
      try {
        final related = await MarketplaceService.fetchRelatedListings(
          itemId: item.id,
          limit: 8,
        );
        if (mounted) {
          setState(() {
            _relatedItems = _applyRelatedTierRules(item, related);
            _isLoadingRelated = false;
          });
        }
      } catch (_) {
        if (mounted) setState(() => _isLoadingRelated = false);
      }
    }
  }

  Future<void> _handleToggleBookmark() async {
    final item = _item;
    if (item == null) return;

    if (!SupabaseService.isAuthenticated) {
      AuthModal.show(
        context,
        title: 'Inicia sesión para guardar',
        subtitle:
            'Para guardar este producto en tus marcadores debes iniciar sesión.',
        onAuthenticated: _handleToggleBookmark,
      );
      return;
    }

    final previousBookmarked = item.isBookmarked;
    setState(() {
      _item = item.copyWith(isBookmarked: !previousBookmarked);
    });

    try {
      final result = await MarketplaceService.toggleBookmark(item.id);
      if (!mounted) return;
      if (result != !previousBookmarked) {
        setState(() {
          _item = item.copyWith(isBookmarked: result);
        });
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result ? 'Guardado en tus productos' : 'Eliminado de tus guardados',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _item = item.copyWith(isBookmarked: previousBookmarked);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo actualizar el marcador. Inténtalo de nuevo.',
          ),
        ),
      );
    }
  }

  Future<void> _handleToggleUpvote() async {
    final item = _item;
    if (item == null) return;

    if (!SupabaseService.isAuthenticated) {
      AuthModal.show(
        context,
        title: 'Inicia sesión para apoyar',
        subtitle:
            'Para dar un voto de utilidad a esta publicación debes iniciar sesión.',
        onAuthenticated: _handleToggleUpvote,
      );
      return;
    }

    final prevUpvoted = item.isUpvotedByMe;
    final prevCount = item.upvotes;
    final newCount = prevUpvoted
        ? (prevCount - 1).clamp(0, 999999)
        : prevCount + 1;

    setState(() {
      _item = item.copyWith(isUpvotedByMe: !prevUpvoted, upvotes: newCount);
    });

    final success = await MarketplaceService.toggleUpvote(item);
    if (!mounted) return;
    if (success != !prevUpvoted) {
      setState(() {
        _item = item.copyWith(isUpvotedByMe: prevUpvoted, upvotes: prevCount);
      });
    }
  }

  Future<void> _handleContactChannel(String channel, String url) async {
    final item = _item;
    if (item == null) return;

    // Track intent asynchronously without blocking
    MarketplaceService.trackEvent(item.id, 'click_$channel');

    await UrlUtils.openUrl(context, url);
  }

  Future<void> _handleShare() async {
    final item = _item;
    if (item == null) return;

    MarketplaceService.trackEvent(item.id, 'share');

    final locationSummary = _formatShareLocation(item);
    final locationLine = locationSummary.isNotEmpty
        ? '\n\nUbicación: $locationSummary'
        : '';
    final shareText =
        '${item.title} - ${item.formattedPrice}\n\n${item.description}$locationLine\n— Vendedor: ${item.sellerBusinessName ?? item.authorAlias} en Zanate';

    try {
      await SharePlus.instance.share(
        ShareParams(text: shareText, subject: item.title),
      );
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: shareText));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'El enlace de la publicación se copió al portapapeles.',
          ),
          backgroundColor: ZanateColors.zanateBlack,
        ),
      );
    }
  }

  void _handleReport() {
    final item = _item;
    if (item == null) return;

    ReportDialog.show(
      context,
      title: 'Reportar Publicación',
      subtitle: 'Anuncio: ${item.title}',
      onSubmitted: (reason) async {
        final ok = await MarketplaceService.reportListing(
          itemId: item.id,
          reason: reason,
          sellerUserId: item.userId,
          sellerAlias: item.authorAlias,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok
                  ? 'Publicación reportada. Gracias por cuidar la comunidad.'
                  : 'No se pudo enviar el reporte.',
            ),
            backgroundColor: ZanateColors.zanateBlack,
          ),
        );
        if (ok) Navigator.of(context).pop();
      },
    );
  }

  String _getCategoryLabel(String catId) {
    final match = USACConstants.marketplaceCategories.where(
      (c) => c.id == catId,
    );
    return match.isNotEmpty ? match.first.label : 'General';
  }

  String _getSedeName(String sedeId) {
    final match = USACConstants.sedes.where((s) => s['id'] == sedeId);
    return match.isNotEmpty ? match.first['nombre'] ?? 'Sede' : sedeId;
  }

  bool _hasSpecificSede(MarketplaceItem item) {
    final s = item.sede.trim().toLowerCase();
    return s.isNotEmpty && s != 'todas';
  }

  bool _hasSpecificFacultad(MarketplaceItem item) {
    final f = item.facultad.trim().toLowerCase();
    return f.isNotEmpty && f != 'todas';
  }

  bool _hasSpecificBuilding(MarketplaceItem item) {
    final b = item.buildingCode.trim().toLowerCase();
    return b.isNotEmpty && b != 'todos';
  }

  String _formatShareLocation(MarketplaceItem item) {
    if (item.locationDetail.trim().isNotEmpty) {
      return item.locationDetail.trim();
    }
    if (_hasSpecificBuilding(item)) {
      return 'Edificio ${item.buildingCode.trim()}';
    }
    if (_hasSpecificSede(item)) {
      return _getSedeName(item.sede);
    }
    return '';
  }

  List<String> _validReferenceLinks(MarketplaceItem item) {
    return item.socialLinks
        .map((e) => e.trim())
        .where((e) => e.startsWith('http://') || e.startsWith('https://'))
        .toList();
  }

  IconData _iconForLink(String url) {
    final lower = url.toLowerCase();
    if (lower.contains('instagram.com')) return PhosphorIconsFill.instagramLogo;
    if (lower.contains('facebook.com') || lower.contains('fb.watch')) {
      return PhosphorIconsFill.facebookLogo;
    }
    if (lower.contains('tiktok.com')) return PhosphorIconsFill.tiktokLogo;
    if (lower.contains('youtube.com') || lower.contains('youtu.be')) {
      return PhosphorIconsFill.youtubeLogo;
    }
    if (lower.contains('wa.me') || lower.contains('whatsapp.com')) {
      return PhosphorIconsFill.whatsappLogo;
    }
    if (lower.contains('t.me') || lower.contains('telegram.me')) {
      return PhosphorIconsFill.telegramLogo;
    }
    return PhosphorIconsRegular.arrowSquareOut;
  }

  String _labelForLink(String url) {
    final uri = Uri.tryParse(url);
    final host = (uri?.host ?? '').replaceFirst(RegExp(r'^www\.'), '');
    if (host.contains('instagram.com')) return 'Publicación en Instagram';
    if (host.contains('facebook.com') || host.contains('fb.watch')) {
      return 'Publicación en Facebook';
    }
    if (host.contains('tiktok.com')) return 'Video en TikTok';
    if (host.contains('youtube.com') || host.contains('youtu.be')) {
      return 'Video en YouTube';
    }
    if (host.isNotEmpty) return host;
    return url;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isDesktop = Responsive.isDesktop(context);

    if (_isLoading && _item == null) {
      return MarketplaceTheme.wrap(
        context,
        Scaffold(
          backgroundColor: ZanateColors.bg(isDark),
          appBar: AppBar(
            centerTitle: true,
            leading: IconButton(
              tooltip: 'Volver',
              icon: PhosphorIcon(
                PhosphorIconsBold.caretLeft,
                size: 22,
                color: ZanateColors.textPrimary(isDark),
              ),
              onPressed: () => Navigator.of(context).pop(),
            ),
            title: const Text('Cargando anuncio...'),
          ),
          body: const Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (_hasError || _item == null) {
      return MarketplaceTheme.wrap(
        context,
        Scaffold(
          backgroundColor: ZanateColors.bg(isDark),
          appBar: AppBar(
            centerTitle: true,
            leading: IconButton(
              tooltip: 'Volver',
              icon: PhosphorIcon(
                PhosphorIconsBold.caretLeft,
                size: 22,
                color: ZanateColors.textPrimary(isDark),
              ),
              onPressed: () => Navigator.of(context).pop(),
            ),
            title: const Text('Publicación'),
          ),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    PhosphorIconsRegular.warningCircle,
                    size: 48,
                    color: Color(0xFFEF4444),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _errorMessage ?? 'No pudimos cargar esta publicación.',
                    style: theme.textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 18),
                  ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Volver'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final item = _item!;

    return MarketplaceTheme.wrap(
      context,
      Scaffold(
        backgroundColor: ZanateColors.bg(isDark),
        appBar: AppBar(
          centerTitle: true,
          leading: IconButton(
            tooltip: 'Volver',
            icon: PhosphorIcon(
              PhosphorIconsBold.caretLeft,
              size: 22,
              color: ZanateColors.textPrimary(isDark),
            ),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: Text(
            item.title,
            style: GoogleFonts.outfit(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : ZanateColors.zanateBlack,
            ),
          ),
          actions: [
            IconButton(
              tooltip: item.isBookmarked
                  ? 'Quitar de guardados'
                  : 'Guardar publicación',
              icon: PhosphorIcon(
                item.isBookmarked
                    ? PhosphorIconsFill.bookmarkSimple
                    : PhosphorIconsRegular.bookmarkSimple,
                color: item.isBookmarked
                    ? ZanateColors.zanateEyeYellow
                    : (isDark ? Colors.white : ZanateColors.zanateBlack),
              ),
              onPressed: _handleToggleBookmark,
            ),
            IconButton(
              tooltip: 'Compartir publicación',
              icon: const Icon(PhosphorIconsRegular.shareNetwork),
              onPressed: _handleShare,
            ),
            PopupMenuButton<String>(
              tooltip: 'Más opciones',
              onSelected: (val) {
                if (val == 'report') _handleReport();
              },
              itemBuilder: (ctx) => [
                const PopupMenuItem(
                  value: 'report',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        PhosphorIconsRegular.flag,
                        size: 16,
                        color: Color(0xFFEF4444),
                      ),
                      SizedBox(width: 8),
                      Text('Reportar publicación'),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final maxContentW = isDesktop ? 760.0 : constraints.maxWidth;
            final effectiveW = math.min(constraints.maxWidth, maxContentW);
            final horizontalPad =
                ((constraints.maxWidth - effectiveW) / 2).clamp(
                  0.0,
                  double.infinity,
                ) +
                16.0;
            final showRelated =
                item.sellerPlanId != 'business_local' &&
                (_relatedItems.isNotEmpty || _isLoadingRelated);

            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPad,
                    12,
                    horizontalPad,
                    showRelated ? 24 : 12,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Notice if item is under review
                        if (item.isUnderReview)
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFFF59E0B,
                              ).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  PhosphorIconsBold.shieldWarning,
                                  color: isDark
                                      ? ZanateColors.zanateEyeYellow
                                      : const Color(0xFFD97706),
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Esta publicación está en revisión por moderación comunitaria. Solo tú puedes verla por ahora.',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? const Color(0xFFFDE68A)
                                          : const Color(0xFFB45309),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                        // Notice if item is sold
                        if (item.isSold)
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFFEF4444,
                              ).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  PhosphorIconsBold.tag,
                                  color: isDark
                                      ? const Color(0xFFF87171)
                                      : const Color(0xFFDC2626),
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Este artículo ya fue vendido.',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: isDark
                                          ? const Color(0xFFF87171)
                                          : const Color(0xFFDC2626),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                        // BLOQUE 1: Multimedia
                        _buildBlock1Gallery(item, isDark),
                        const SizedBox(height: 18),

                        // BLOQUE 2: Información principal
                        _buildBlock2MainInfo(item, isDark, theme),
                        const SizedBox(height: 20),

                        // BLOQUE 3: Vendedor y presencia
                        _buildBlock3Seller(item, isDark, theme),
                        const SizedBox(height: 20),

                        // BLOQUE 4: Acciones de contacto
                        _buildBlock4Actions(item, isDark, theme),
                        const SizedBox(height: 24),

                        // BLOQUE 5: Más productos de este vendedor
                        if (_sellerOtherItems.isNotEmpty ||
                            _isLoadingSellerItems)
                          _buildBlock5SellerOtherItems(item, isDark, theme),
                      ],
                    ),
                  ),
                ),

                // BLOQUE 6: Productos similares de otros vendedores (virtualizado)
                if (showRelated) ..._buildBlock6RelatedSlivers(isDark, horizontalPad),
              ],
            );
          },
        ),
      ),
    );
  }

  // BLOQUE 1
  Widget _buildBlock1Gallery(MarketplaceItem item, bool isDark) {
    if (item.imageUrls.isEmpty &&
        (item.videoUrl == null || item.videoUrl!.isEmpty)) {
      return Container(
        height: 200,
        decoration: BoxDecoration(
          color: ZanateColors.surface(isDark),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Center(
          child: Icon(
            PhosphorIconsRegular.image,
            size: 56,
            color: ZanateColors.textMuted(isDark),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (item.imageUrls.isNotEmpty)
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              children: [
                AspectRatio(
                  aspectRatio: 4 / 3,
                  child: Container(
                    color: ZanateColors.surface(isDark),
                    child: PageView.builder(
                      controller: _imagePageController,
                      itemCount: item.imageUrls.length,
                      onPageChanged: (idx) =>
                          setState(() => _currentImageIndex = idx),
                      itemBuilder: (ctx, i) {
                        final img = item.imageUrls[i];
                        return InkWell(
                          onTap: () => ImageViewerDialog.show(
                            context,
                            imageUrl: img,
                            title:
                                '${item.title} · ${i + 1}/${item.imageUrls.length}',
                          ),
                          child: ZanateNetworkImage(
                            img,
                            fit: BoxFit.cover,
                            maxPhysicalExtent: 1200,
                            errorBuilder: (context, error, stackTrace) =>
                                Center(
                                  child: Icon(
                                    PhosphorIconsRegular.imageBroken,
                                    size: 48,
                                    color: ZanateColors.textMuted(isDark),
                                  ),
                                ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                if (item.imageUrls.length > 1)
                  Positioned(
                    bottom: 10,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${_currentImageIndex + 1}/${item.imageUrls.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

        if (item.imageUrls.length > 1) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 54,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: item.imageUrls.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (ctx, i) {
                final isSelected = i == _currentImageIndex;
                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    setState(() => _currentImageIndex = i);
                    _imagePageController.animateToPage(
                      i,
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                    );
                  },
                  child: Container(
                    width: 68,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected
                            ? ZanateColors.focusBorder(isDark)
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ZanateNetworkImage(
                      item.imageUrls[i],
                      fit: BoxFit.cover,
                      maxPhysicalExtent: 180,
                      errorBuilder: (_, _, _) => Container(
                        color: ZanateColors.surface(isDark),
                        child: Icon(
                          PhosphorIconsRegular.image,
                          size: 18,
                          color: ZanateColors.textMuted(isDark),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],

        // Video button if exists (no autoplay)
        if (item.videoUrl != null && item.videoUrl!.isNotEmpty) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              side: BorderSide(
                color: ZanateColors.focusBorder(isDark),
                width: 1.2,
              ),
            ),
            icon: Icon(
              PhosphorIconsFill.playCircle,
              color: ZanateColors.focusBorder(isDark),
              size: 20,
            ),
            label: Text(
              'Ver video promocional',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: ZanateColors.focusBorder(isDark),
              ),
            ),
            onPressed: () => UrlUtils.openUrl(context, item.videoUrl!),
          ),
        ],
      ],
    );
  }

  // BLOQUE 2
  Widget _buildBlock2MainInfo(
    MarketplaceItem item,
    bool isDark,
    ThemeData theme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Title
        Semantics(
          header: true,
          child: Text(
            item.title,
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w700,
              fontSize: 22,
              height: 1.25,
              color: isDark ? Colors.white : ZanateColors.zanateBlack,
            ),
          ),
        ),
        const SizedBox(height: 8),

        // Price Row
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: item.isFree
                    ? ZanateColors.zanateEyeYellow
                    : (isDark ? Colors.white : ZanateColors.zanateBlack),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                item.formattedPrice,
                style: GoogleFonts.outfit(
                  color: item.isFree
                      ? ZanateColors.zanateBlack
                      : (isDark ? ZanateColors.zanateBlack : Colors.white),
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
            ),
            const SizedBox(width: 10),
            // Status Chip
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: item.isSold
                    ? const Color(0xFFEF4444).withValues(alpha: 0.15)
                    : (item.isReserved
                          ? const Color(0xFFF59E0B).withValues(alpha: 0.15)
                          : const Color(0xFF10B981).withValues(alpha: 0.15)),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                item.isSold
                    ? 'Vendido'
                    : (item.isReserved ? 'Reservado' : 'Disponible'),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: item.isSold
                      ? const Color(0xFFDC2626)
                      : (item.isReserved
                            ? const Color(0xFFD97706)
                            : const Color(0xFF059669)),
                ),
              ),
            ),
            const Spacer(),
            Text(
              TimeUtils.timeAgo(item.createdAt),
              style: TextStyle(
                fontSize: 11,
                color: isDark
                    ? const Color(0xFF94A3B8)
                    : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),

        // Price reference note
        Text(
          'Precio referencial. Coordina el pago y la entrega directamente con el vendedor.',
          style: TextStyle(
            fontSize: 10.5,
            fontStyle: FontStyle.italic,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
          ),
        ),
        const SizedBox(height: 12),

        // Location & Category Chips (ubicación de entrega opcional)
        Builder(
          builder: (context) {
            final hasSede = _hasSpecificSede(item);
            final hasFacultad = _hasSpecificFacultad(item);
            final hasBuilding = _hasSpecificBuilding(item);
            final hasLocationDetail = item.locationDetail.trim().isNotEmpty;
            final hasAnyLocation =
                hasSede || hasFacultad || hasBuilding || hasLocationDetail;
            final referenceLinks = _validReferenceLinks(item);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    Chip(
                      avatar: const Icon(PhosphorIconsRegular.tag, size: 14),
                      label: Text(_getCategoryLabel(item.category)),
                      visualDensity: VisualDensity.compact,
                    ),
                    if (hasSede)
                      Chip(
                        avatar: const Icon(
                          PhosphorIconsRegular.mapPin,
                          size: 14,
                        ),
                        label: Text(_getSedeName(item.sede)),
                        visualDensity: VisualDensity.compact,
                      ),
                    if (hasFacultad)
                      Chip(
                        avatar: const Icon(
                          PhosphorIconsRegular.buildings,
                          size: 14,
                        ),
                        label: Text(item.facultad.toUpperCase()),
                        visualDensity: VisualDensity.compact,
                      ),
                    if (hasBuilding)
                      Chip(
                        avatar: const Icon(
                          PhosphorIconsRegular.door,
                          size: 14,
                        ),
                        label: Text('Edificio ${item.buildingCode}'),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
                if (hasLocationDetail) ...[
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PhosphorIcon(
                        PhosphorIconsRegular.navigationArrow,
                        size: 14,
                        color: isDark
                            ? ZanateColors.zanateEyeYellow
                            : ZanateColors.zanateBlack,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Punto de entrega: ${item.locationDetail}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ] else if (!hasAnyLocation) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      PhosphorIcon(
                        PhosphorIconsRegular.mapPin,
                        size: 14,
                        color: ZanateColors.textMuted(isDark),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Entrega a coordinar con el vendedor',
                          style: TextStyle(
                            fontSize: 12,
                            color: ZanateColors.textMuted(isDark),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                // Description
                Text(
                  item.description,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                ),
                if (referenceLinks.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Enlaces de referencia',
                    style: GoogleFonts.outfit(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : ZanateColors.zanateBlack,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: referenceLinks.map((link) {
                      return ActionChip(
                        avatar: Icon(
                          _iconForLink(link),
                          size: 15,
                          color: isDark
                              ? ZanateColors.zanateEyeYellow
                              : ZanateColors.zanateBlack,
                        ),
                        label: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 240),
                          child: Text(
                            _labelForLink(link),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? Colors.white
                                  : ZanateColors.zanateBlack,
                            ),
                          ),
                        ),
                        backgroundColor: ZanateColors.surface(isDark),
                        side: BorderSide.none,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        onPressed: () => UrlUtils.openUrl(context, link),
                      );
                    }).toList(),
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  // BLOQUE 3
  Widget _buildBlock3Seller(
    MarketplaceItem item,
    bool isDark,
    ThemeData theme,
  ) {
    final sellerName =
        (item.sellerBusinessName != null &&
            item.sellerBusinessName!.trim().isNotEmpty)
        ? item.sellerBusinessName!
        : item.authorAlias;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ZanateColors.surface(isDark),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: ZanateColors.zanateEyeYellow,
                child: Text(
                  sellerName.isNotEmpty ? sellerName[0].toUpperCase() : 'U',
                  style: GoogleFonts.outfit(
                    color: ZanateColors.zanateBlack,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            sellerName,
                            style: GoogleFonts.outfit(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? Colors.white
                                  : ZanateColors.zanateBlack,
                            ),
                          ),
                        ),
                        if (item.isSellerVerified) ...[
                          const SizedBox(width: 5),
                          Tooltip(
                            message: 'Identidad verificada',
                            child: PhosphorIcon(
                              PhosphorIconsFill.sealCheck,
                              size: 16,
                              color: isDark
                                  ? ZanateColors.zanateEyeYellow
                                  : ZanateColors.zanateBlack,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.sellerBadgeText ??
                          (item.sellerPlanName.isNotEmpty
                              ? item.sellerPlanName
                              : 'Vendedor'),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : ZanateColors.mutedText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (item.sellerPublicId != null &&
                  item.sellerPublicId!.isNotEmpty)
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialURLRoute(
                        builder: (_) => StoreProfileScreen(
                          sellerPublicId: item.sellerPublicId!,
                        ),
                      ),
                    );
                  },
                  child: Text(
                    'Ver tienda',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? ZanateColors.zanateEyeYellow
                          : ZanateColors.zanateBlack,
                    ),
                  ),
                ),
            ],
          ),

          // Presence in campus indicator if isOnCampus
          if (item.sellerIsOnCampus) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    PhosphorIconsFill.mapPin,
                    size: 14,
                    color: Color(0xFF059669),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    item.sellerBuildingCode != null &&
                            item.sellerBuildingCode!.isNotEmpty
                        ? 'Entregando ahora en edificio ${item.sellerBuildingCode}'
                        : 'Entregando ahora en el campus',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF059669),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // BLOQUE 4
  Widget _buildBlock4Actions(
    MarketplaceItem item,
    bool isDark,
    ThemeData theme,
  ) {
    if (item.isSold) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: ZanateColors.pill(isDark),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Center(
          child: Text(
            'El contacto directo está deshabilitado porque este artículo ya fue vendido.',
            style: TextStyle(
              fontSize: 12,
              color: ZanateColors.textMuted(isDark),
            ),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final hasWhatsapp = item.whatsappUrl != null;
    final hasSecondary =
        item.telegramUrl != null ||
        item.instagramUrl != null ||
        item.messengerUrl != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasWhatsapp || hasSecondary) ...[
          Text(
            'Canales de contacto',
            style: GoogleFonts.outfit(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : ZanateColors.zanateBlack,
            ),
          ),
          const SizedBox(height: 10),
        ] else ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: ZanateColors.surface(isDark),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'El vendedor aún no ha configurado canales de contacto directos.',
              style: TextStyle(
                fontSize: 12,
                color: ZanateColors.textMuted(isDark),
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],

        // Primary WhatsApp Button
        if (hasWhatsapp)
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF25D366),
              foregroundColor: Colors.white,
              elevation: 0,
              minimumSize: const Size(double.infinity, 52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(PhosphorIconsFill.whatsappLogo, size: 22),
            label: Text(
              'Contactar por WhatsApp',
              style: GoogleFonts.outfit(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            onPressed: () =>
                _handleContactChannel('whatsapp', item.whatsappUrl!),
          ),

        if (hasSecondary) ...[
          if (hasWhatsapp) const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (item.telegramUrl != null)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(
                    PhosphorIconsFill.telegramLogo,
                    size: 16,
                    color: Color(0xFF0088CC),
                  ),
                  label: const Text(
                    'Telegram',
                    style: TextStyle(fontSize: 12),
                  ),
                  onPressed: () =>
                      _handleContactChannel('telegram', item.telegramUrl!),
                ),
              if (item.instagramUrl != null)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(
                    PhosphorIconsFill.instagramLogo,
                    size: 16,
                    color: Color(0xFFE1306C),
                  ),
                  label: const Text(
                    'Instagram',
                    style: TextStyle(fontSize: 12),
                  ),
                  onPressed: () =>
                      _handleContactChannel('instagram', item.instagramUrl!),
                ),
              if (item.messengerUrl != null)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(
                    PhosphorIconsFill.messengerLogo,
                    size: 16,
                    color: Color(0xFF0084FF),
                  ),
                  label: const Text(
                    'Messenger',
                    style: TextStyle(fontSize: 12),
                  ),
                  onPressed: () =>
                      _handleContactChannel('messenger', item.messengerUrl!),
                ),
            ],
          ),
        ],

        const SizedBox(height: 12),
        // Row with Upvote & Bookmark & Report
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Upvote button
            InkWell(
              onTap: _handleToggleUpvote,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: item.isUpvotedByMe
                      ? ZanateColors.zanateEyeYellow.withValues(
                          alpha: isDark ? 0.22 : 0.30,
                        )
                      : ZanateColors.surface(isDark),
                  borderRadius: BorderRadius.circular(14),
                  border: item.isUpvotedByMe
                      ? Border.all(
                          color: ZanateColors.focusBorder(isDark),
                          width: 1.2,
                        )
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      item.isUpvotedByMe
                          ? PhosphorIconsFill.thumbsUp
                          : PhosphorIconsRegular.thumbsUp,
                      size: 16,
                      color: item.isUpvotedByMe
                          ? ZanateColors.focusBorder(isDark)
                          : ZanateColors.textMuted(isDark),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${item.upvotes} votos de utilidad',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: item.isUpvotedByMe
                            ? ZanateColors.focusBorder(isDark)
                            : ZanateColors.textSecondary(isDark),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Bookmark button
            IconButton(
              tooltip: item.isBookmarked ? 'Guardado' : 'Guardar',
              icon: PhosphorIcon(
                item.isBookmarked
                    ? PhosphorIconsFill.bookmarkSimple
                    : PhosphorIconsRegular.bookmarkSimple,
                color: item.isBookmarked
                    ? ZanateColors.zanateEyeYellow
                    : (isDark ? Colors.white : ZanateColors.zanateBlack),
              ),
              onPressed: _handleToggleBookmark,
            ),

            // Report button
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFEF4444),
                minimumSize: const Size(48, 48),
              ),
              icon: const Icon(PhosphorIconsRegular.flag, size: 14),
              label: const Text('Reportar', style: TextStyle(fontSize: 11.5)),
              onPressed: _handleReport,
            ),
          ],
        ),
      ],
    );
  }

  // BLOQUE 5
  Widget _buildBlock5SellerOtherItems(
    MarketplaceItem item,
    bool isDark,
    ThemeData theme,
  ) {
    final sellerName = item.sellerBusinessName ?? item.authorAlias;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  'Más productos de $sellerName',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
            if (item.sellerPublicId != null && item.sellerPublicId!.isNotEmpty)
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialURLRoute(
                      builder: (_) => StoreProfileScreen(
                        sellerPublicId: item.sellerPublicId!,
                      ),
                    ),
                  );
                },
                child: const Text(
                  'Ver tienda completa',
                  style: TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 196,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: _sellerOtherItems.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (ctx, i) {
              final other = _sellerOtherItems[i];
              return InkWell(
                onTap: () {
                  Navigator.of(context).pushReplacement(
                    MaterialURLRoute(
                      builder: (_) => ProductDetailScreen(
                        itemId: other.id,
                        initialItem: other,
                      ),
                    ),
                  );
                },
                child: Container(
                  width: 145,
                  decoration: BoxDecoration(
                    color: ZanateColors.card(isDark),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 90,
                        width: double.infinity,
                        color: ZanateColors.surface(isDark),
                        child: other.imageUrls.isNotEmpty
                            ? ZanateNetworkImage(
                                other.imageUrls.first,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => PhosphorIcon(
                                  PhosphorIconsRegular.image,
                                  size: 24,
                                  color: ZanateColors.textMuted(isDark),
                                ),
                              )
                            : PhosphorIcon(
                                PhosphorIconsRegular.storefront,
                                size: 24,
                                color: ZanateColors.textMuted(isDark),
                              ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                other.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.outfit(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? Colors.white
                                      : ZanateColors.zanateBlack,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                other.formattedPrice,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: isDark
                                      ? ZanateColors.zanateEyeYellow
                                      : ZanateColors.zanateBlack,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // BLOQUE 6 (Slivers virtualizados)
  List<Widget> _buildBlock6RelatedSlivers(bool isDark, double horizontalPad) {
    return [
      SliverPadding(
        padding: EdgeInsets.fromLTRB(horizontalPad, 0, horizontalPad, 12),
        sliver: SliverToBoxAdapter(
          child: Semantics(
            header: true,
            child: Text(
              'También te puede interesar',
              style: GoogleFonts.outfit(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: isDark ? Colors.white : ZanateColors.zanateBlack,
              ),
            ),
          ),
        ),
      ),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(horizontalPad, 0, horizontalPad, 32),
        sliver: SliverGrid.builder(
          itemCount: _relatedItems.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 0.72,
          ),
          itemBuilder: (ctx, i) {
            final rel = _relatedItems[i];
            return InkWell(
              onTap: () {
                Navigator.of(context).push(
                  MaterialURLRoute(
                    builder: (_) =>
                        ProductDetailScreen(itemId: rel.id, initialItem: rel),
                  ),
                );
              },
              child: Container(
                decoration: BoxDecoration(
                  color: ZanateColors.card(isDark),
                  borderRadius: BorderRadius.circular(14),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        color: ZanateColors.surface(isDark),
                        child: rel.imageUrls.isNotEmpty
                            ? ZanateNetworkImage(
                                rel.imageUrls.first,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => PhosphorIcon(
                                  PhosphorIconsRegular.image,
                                  size: 28,
                                  color: ZanateColors.textMuted(isDark),
                                ),
                              )
                            : PhosphorIcon(
                                PhosphorIconsRegular.storefront,
                                size: 28,
                                color: ZanateColors.textMuted(isDark),
                              ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            rel.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.outfit(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? Colors.white
                                  : ZanateColors.zanateBlack,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            rel.formattedPrice,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: isDark
                                  ? ZanateColors.zanateEyeYellow
                                  : ZanateColors.zanateBlack,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            rel.sellerBusinessName != null &&
                                    rel.sellerBusinessName!.trim().isNotEmpty
                                ? rel.sellerBusinessName!
                                : rel.authorAlias,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF64748B),
                            ),
                          ),
                          if (_isPrioritySellerPlan(rel.sellerPlanId)) ...[
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: ZanateColors.zanateEyeYellow
                                    .withValues(alpha: isDark ? 0.2 : 0.3),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                rel.sellerPlanId == 'business_local'
                                    ? 'Local Oficial'
                                    : 'Emprendedor',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? ZanateColors.zanateEyeYellow
                                      : ZanateColors.zanateBlack,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    ];
  }
}

class MaterialURLRoute<T> extends MaterialPageRoute<T> {
  MaterialURLRoute({required super.builder});
}
