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
import '../../../core/utils/business_hours_helper.dart';
import '../../../core/utils/responsive.dart';
import '../../shared/widgets/empty_state_widget.dart';
import '../../shared/widgets/report_dialog.dart';
import '../marketplace_theme.dart';
import 'product_detail_screen.dart';

class StoreProfileScreen extends StatefulWidget {
  final String sellerPublicId;
  final SellerProfile? initialProfile;
  final List<MarketplaceItem>? initialCatalog;

  const StoreProfileScreen({
    super.key,
    required this.sellerPublicId,
    this.initialProfile,
    this.initialCatalog,
  });

  @override
  State<StoreProfileScreen> createState() => _StoreProfileScreenState();
}

class _StoreProfileScreenState extends State<StoreProfileScreen> {
  SellerProfile? _profile;
  List<MarketplaceItem> _catalog = [];
  bool _isLoading = true;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _profile = widget.initialProfile;
    if (widget.initialCatalog != null) {
      _catalog = List<MarketplaceItem>.from(widget.initialCatalog!);
    }
    if (widget.initialProfile != null && widget.initialCatalog != null) {
      _isLoading = false;
    } else {
      _loadStoreData();
    }
  }

  Future<void> _loadStoreData() async {
    setState(() => _isLoading = true);

    try {
      final results = await Future.wait([
        MarketplaceService.fetchSellerProfile(widget.sellerPublicId),
        MarketplaceService.fetchSellerCatalog(
          sellerPublicId: widget.sellerPublicId,
          limit: 30,
        ),
      ]);

      if (!mounted) return;
      final fetchedProfile = results[0] as SellerProfile?;
      final fetchedCatalog = results[1] as List<MarketplaceItem>;

      if (fetchedProfile != null) {
        setState(() {
          _profile = fetchedProfile;
          _catalog = fetchedCatalog;
          _isLoading = false;
          _hasError = false;
        });
      } else if (_profile == null) {
        setState(() {
          _isLoading = false;
          _hasError = true;
        });
      } else {
        setState(() {
          _catalog = fetchedCatalog;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      if (_profile == null) {
        setState(() {
          _isLoading = false;
          _hasError = true;
        });
      } else {
        setState(() => _isLoading = false);
      }
    }
  }

  void _handleShareStore() {
    final prof = _profile;
    if (prof == null) return;

    final storeName = prof.businessName ?? prof.displayName;
    final shareText =
        'Visita la tienda "$storeName" en el Marketplace de Zanate.\n'
        'Catálogo de productos y contacto directo.';

    try {
      SharePlus.instance.share(
        ShareParams(text: shareText, subject: 'Tienda $storeName'),
      );
    } catch (_) {
      Clipboard.setData(ClipboardData(text: shareText));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El enlace de la tienda se copió al portapapeles.'),
          backgroundColor: ZanateColors.zanateBlack,
        ),
      );
    }
  }

  void _handleReportStore() {
    final prof = _profile;
    if (prof == null) return;

    final firstItemId = _catalog.isNotEmpty ? _catalog.first.id : prof.publicId;

    ReportDialog.show(
      context,
      title: 'Reportar Tienda',
      subtitle: 'Comercio: ${prof.businessName ?? prof.displayName}',
      onSubmitted: (reason) async {
        final ok = await MarketplaceService.reportListing(
          itemId: firstItemId,
          reason: 'Reporte a tienda [${prof.publicId}]: $reason',
          sellerUserId: null,
          sellerAlias: prof.displayName,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok
                  ? 'Tienda reportada. Gracias por cuidar la comunidad.'
                  : 'No se pudo enviar el reporte.',
            ),
            backgroundColor: ZanateColors.zanateBlack,
          ),
        );
      },
    );
  }

  void _openEditStoreSheet() {
    final prof = _profile;
    if (prof == null) return;

    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (ctx) =>
            _EditStoreScreen(profile: prof, onProfileUpdated: _loadStoreData),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isDesktop = Responsive.isDesktop(context);

    if (_isLoading && _profile == null) {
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
            title: const Text('Cargando tienda...'),
          ),
          body: const Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (_hasError || _profile == null) {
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
            title: const Text('Tienda'),
          ),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    PhosphorIconsRegular.storefront,
                    size: 48,
                    color: Color(0xFFEF4444),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'No pudimos cargar la información de esta tienda.',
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

    final prof = _profile!;
    final storeName =
        (prof.businessName != null && prof.businessName!.trim().isNotEmpty)
        ? prof.businessName!
        : prof.displayName;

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
            storeName,
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w700,
              fontSize: 16.5,
              color: isDark ? Colors.white : ZanateColors.zanateBlack,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Compartir tienda',
              icon: const Icon(PhosphorIconsRegular.shareNetwork),
              onPressed: _handleShareStore,
            ),
            if (prof.isMyStore)
              IconButton(
                tooltip: 'Editar tienda',
                icon: const Icon(PhosphorIconsRegular.pencilSimple),
                onPressed: _openEditStoreSheet,
              )
            else
              PopupMenuButton<String>(
                tooltip: 'Más opciones',
                onSelected: (val) {
                  if (val == 'report') _handleReportStore();
                },
                itemBuilder: (ctx) => [
                  const PopupMenuItem(
                    value: 'report',
                    child: Row(
                      children: [
                        Icon(
                          PhosphorIconsRegular.flag,
                          size: 16,
                          color: Color(0xFFEF4444),
                        ),
                        SizedBox(width: 8),
                        Text('Reportar tienda'),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _loadStoreData,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final maxContentW = isDesktop ? 1000.0 : constraints.maxWidth;
              final effectiveW = constraints.maxWidth < maxContentW
                  ? constraints.maxWidth
                  : maxContentW;
              final horizontalPad = ((constraints.maxWidth - effectiveW) / 2)
                  .clamp(0.0, double.infinity);

              return CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: horizontalPad),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 1. Store Header (Banner + Avatar + Info)
                          _buildHeader(prof, isDark, theme),
                          const SizedBox(height: 16),

                          // 2. Catalog Section Header
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Semantics(
                                    header: true,
                                    child: Text(
                                      'Catálogo de publicaciones',
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 16,
                                          ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${_catalog.length} disponibles',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark
                                        ? const Color(0xFF94A3B8)
                                        : const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                      ),
                    ),
                  ),
                  if (_catalog.isEmpty)
                    SliverPadding(
                      padding: EdgeInsets.symmetric(
                        horizontal: horizontalPad + 16,
                      ),
                      sliver: const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 40),
                          child: EmptyStateWidget(
                            icon: PhosphorIconsRegular.storefront,
                            title:
                                'Esta tienda aún no tiene publicaciones activas',
                            description:
                                'Vuelve más tarde para descubrir nuevos productos o tutorías.',
                          ),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPad + 16,
                        0,
                        horizontalPad + 16,
                        32,
                      ),
                      sliver: SliverGrid.builder(
                        itemCount: _catalog.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: isDesktop ? 3 : 2,
                          crossAxisSpacing: isDesktop ? 14 : 10,
                          mainAxisSpacing: isDesktop ? 14 : 10,
                          childAspectRatio: isDesktop ? 0.76 : 0.68,
                        ),
                        itemBuilder: (ctx, i) => _buildCatalogItem(_catalog[i]),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(SellerProfile prof, bool isDark, ThemeData theme) {
    final bannerUrl = prof.businessBannerUrl;
    final logoUrl = prof.businessLogoUrl;
    final storeName = prof.businessName ?? prof.displayName;
    final hoursStatus = BusinessHoursHelper.formatStatus(prof.businessHours);
    final isOpen = BusinessHoursHelper.isOpenNow(prof.businessHours);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Banner
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              height: 130,
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: bannerUrl == null
                    ? const LinearGradient(
                        colors: [
                          ZanateColors.zanateBlack,
                          ZanateColors.darkSurfaceSubtle,
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      )
                    : null,
                image: bannerUrl != null
                    ? DecorationImage(
                        image: zanateResizedNetworkProvider(
                          bannerUrl,
                          context: context,
                          logicalWidth: MediaQuery.sizeOf(
                            context,
                          ).width.clamp(320.0, 1000.0),
                        ),
                        fit: BoxFit.cover,
                      )
                    : null,
              ),
            ),

            // Floating Logo / Avatar
            Positioned(
              left: 20,
              bottom: -32,
              child: Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: ZanateColors.card(isDark),
                  border: Border.all(
                    color: ZanateColors.border(isDark),
                    width: 3,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.15),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: ClipOval(
                  child: logoUrl != null && logoUrl.isNotEmpty
                      ? ZanateNetworkImage(
                          logoUrl,
                          logicalWidth: 76,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _buildAvatarFallback(prof),
                        )
                      : _buildAvatarFallback(prof),
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 36),

        // Info Block
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Store Name & Verified Badge
              Row(
                children: [
                  Flexible(
                    child: Text(
                      storeName,
                      style: GoogleFonts.outfit(
                        fontWeight: FontWeight.w700,
                        fontSize: 21,
                        color: isDark ? Colors.white : ZanateColors.zanateBlack,
                      ),
                    ),
                  ),
                  if (prof.isVerified) ...[
                    const SizedBox(width: 6),
                    PhosphorIcon(
                      PhosphorIconsFill.sealCheck,
                      size: 18,
                      color: isDark
                          ? ZanateColors.zanateEyeYellow
                          : ZanateColors.zanateBlack,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),

              // Plan Badge & Status Chips
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: ZanateColors.zanateEyeYellow,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      prof.badgeText ?? prof.planName,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: ZanateColors.zanateBlack,
                      ),
                    ),
                  ),

                  // Open / Closed Status for local businesses
                  if (prof.businessHours != null &&
                      prof.businessHours!.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: isOpen == true
                            ? const Color(0xFF10B981).withValues(alpha: 0.15)
                            : Colors.grey.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            PhosphorIconsFill.circle,
                            size: 8,
                            color: isOpen == true
                                ? const Color(0xFF059669)
                                : ZanateColors.textMuted(isDark),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            hoursStatus,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: isOpen == true
                                  ? const Color(0xFF059669)
                                  : ZanateColors.textSecondary(isDark),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // Presence on campus
                  if (prof.isOnCampus)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            PhosphorIconsFill.mapPin,
                            size: 12,
                            color: Color(0xFF059669),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            prof.currentBuildingCode != null &&
                                    prof.currentBuildingCode!.isNotEmpty
                                ? 'Entregando ahora · ${prof.currentBuildingCode}'
                                : 'Entregando ahora en el campus',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF059669),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),

              // Description
              if (prof.businessDescription != null &&
                  prof.businessDescription!.isNotEmpty) ...[
                Text(
                  prof.businessDescription!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 13,
                    height: 1.35,
                    color: isDark
                        ? const Color(0xFFCBD5E1)
                        : const Color(0xFF475569),
                  ),
                ),
                const SizedBox(height: 10),
              ],

              // Presence note if available
              if (prof.isOnCampus &&
                  prof.currentLocationNote != null &&
                  prof.currentLocationNote!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Punto de entrega: ${prof.currentLocationNote}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAvatarFallback(SellerProfile prof) {
    return Container(
      color: ZanateColors.zanateBlack,
      child: Center(
        child: Text(
          prof.storeInitials,
          style: GoogleFonts.outfit(
            color: ZanateColors.zanateEyeYellow,
            fontWeight: FontWeight.w800,
            fontSize: 22,
          ),
        ),
      ),
    );
  }

  Widget _buildCatalogItem(MarketplaceItem item) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return RepaintBoundary(
      child: InkWell(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) =>
                  ProductDetailScreen(itemId: item.id, initialItem: item),
            ),
          );
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
            color: ZanateColors.card(isDark),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: ZanateColors.border(isDark), width: 1.0),
          ),
          clipBehavior: Clip.hardEdge,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Container(
                  width: double.infinity,
                  color: ZanateColors.surface(isDark),
                  child: item.imageUrls.isNotEmpty
                      ? ZanateNetworkImage(
                          item.imageUrls.first,
                          logicalHeight: 160,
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
                    item.title,
                    style: GoogleFonts.outfit(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : ZanateColors.zanateBlack,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.formattedPrice,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: isDark
                          ? ZanateColors.zanateEyeYellow
                          : ZanateColors.zanateBlack,
                    ),
                  ),
                  if (item.buildingCode.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Edificio ${item.buildingCode}',
                      style: TextStyle(
                        fontSize: 10,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _EditStoreScreen extends StatefulWidget {
  final SellerProfile profile;
  final VoidCallback onProfileUpdated;

  const _EditStoreScreen({
    required this.profile,
    required this.onProfileUpdated,
  });

  @override
  State<_EditStoreScreen> createState() => _EditStoreScreenState();
}

class _EditStoreScreenState extends State<_EditStoreScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  late final TextEditingController _noteController;
  late bool _isOnCampus;
  String? _selectedBuilding;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.profile.businessName ?? '',
    );
    _descController = TextEditingController(
      text: widget.profile.businessDescription ?? '',
    );
    _noteController = TextEditingController(
      text: widget.profile.currentLocationNote ?? '',
    );
    _isOnCampus = widget.profile.isOnCampus;
    _selectedBuilding = widget.profile.currentBuildingCode ?? 'T-3';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);

    try {
      final success = await MarketplaceService.updateSellerProfile(
        sellerPublicId: widget.profile.publicId,
        businessName: _nameController.text.trim(),
        businessDescription: _descController.text.trim(),
        isCurrentlyOnCampus: _isOnCampus,
        currentBuildingCode: _selectedBuilding,
        currentLocationNote: _noteController.text.trim(),
      );

      if (!mounted) return;
      if (success) {
        widget.onProfileUpdated();
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Perfil de tienda actualizado con éxito.'),
            backgroundColor: Color(0xFF059669),
          ),
        );
      } else {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo guardar la tienda.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error al actualizar: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMobile = Responsive.isMobile(context);
    final scaffoldBg = ZanateColors.bg(isDark);
    final borderColor = ZanateColors.border(isDark);
    final focusColor = ZanateColors.focusBorder(isDark);
    final primaryText = ZanateColors.textPrimary(isDark);

    InputDecoration zanateField(String label) => InputDecoration(
      labelText: label,
      filled: true,
      fillColor: ZanateColors.surface(isDark),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: borderColor, width: 1.2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: borderColor, width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: focusColor, width: 1.6),
      ),
    );

    return MarketplaceTheme.wrap(
      context,
      Scaffold(
        backgroundColor: scaffoldBg,
        appBar: AppBar(
          backgroundColor: scaffoldBg,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            tooltip: 'Volver',
            icon: PhosphorIcon(
              PhosphorIconsBold.caretLeft,
              color: primaryText,
              size: 22,
            ),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: Text(
            'Editar Perfil Comercial',
            style: GoogleFonts.outfit(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: primaryText,
            ),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Divider(height: 1, color: borderColor),
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: isMobile ? 18 : 28,
              vertical: isMobile ? 16 : 24,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      width: 44,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: ZanateColors.zanateEyeYellow,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    TextField(
                      controller: _nameController,
                      style: TextStyle(color: primaryText),
                      decoration: zanateField('Nombre comercial de la tienda'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _descController,
                      style: TextStyle(color: primaryText),
                      maxLines: 3,
                      maxLength: 300,
                      decoration: zanateField(
                        'Descripción de la tienda o productos',
                      ),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeTrackColor: ZanateColors.ctaBg(isDark),
                      title: Text(
                        'Entregando ahora en el campus',
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: primaryText,
                        ),
                      ),
                      subtitle: Text(
                        'Muestra un distintivo verde en tu perfil y publicaciones.',
                        style: TextStyle(color: ZanateColors.textMuted(isDark)),
                      ),
                      value: _isOnCampus,
                      onChanged: (val) => setState(() => _isOnCampus = val),
                    ),
                    if (_isOnCampus) ...[
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        key: ValueKey(_selectedBuilding),
                        initialValue: _selectedBuilding,
                        dropdownColor: ZanateColors.card(isDark),
                        style: TextStyle(color: primaryText, fontSize: 14),
                        decoration: zanateField('Edificio de entrega'),
                        items: USACConstants.campusBuildings
                            .where((b) => b['sede_id'] == 'central')
                            .map(
                              (b) => DropdownMenuItem<String>(
                                value: b['building_code']?.toString(),
                                child: Text(
                                  '${b['building_code']} · ${b['nombre']}',
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (val) =>
                            setState(() => _selectedBuilding = val),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _noteController,
                        style: TextStyle(color: primaryText),
                        maxLength: 120,
                        decoration: zanateField(
                          'Nota de ubicación (ej. Frente a fotocopiadora)',
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isDark
                            ? ZanateColors.zanateEyeYellow
                            : ZanateColors.zanateBlack,
                        foregroundColor: isDark
                            ? ZanateColors.zanateBlack
                            : Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                      onPressed: _isSaving ? null : _save,
                      child: _isSaving
                          ? SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: isDark
                                    ? ZanateColors.zanateBlack
                                    : Colors.white,
                              ),
                            )
                          : const Text(
                              'Guardar Cambios',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                    ),
                    const SizedBox(height: 24),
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
