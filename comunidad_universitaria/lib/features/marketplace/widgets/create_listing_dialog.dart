import 'package:flutter/material.dart';
import '../../shared/widgets/zanate_images.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import '../../../core/constants/zanate_colors.dart';
import '../../../core/constants/categories.dart';
import '../../../core/models/marketplace_item.dart';
import '../../../core/services/local_storage_service.dart';
import '../../../core/services/marketplace_service.dart';
import '../../../core/services/publish_cooldown_service.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/utils/responsive.dart';
import '../../profile/screens/profile_screen.dart';
import '../../profile/widgets/carne_validation_modal.dart';
import '../../shared/widgets/identity_badge_chip.dart';
import '../../../core/models/user_profile.dart';
import '../marketplace_theme.dart';
import 'marketplace_location_picker_dialog.dart';
import 'marketplace_plans_sheet.dart';

class CreateListingDialog extends StatefulWidget {
  final String activeAlias;
  final Function(String newAlias) onAliasChanged;
  final Function(MarketplaceItem newItem) onListingCreated;
  final bool isSponsored;

  const CreateListingDialog({
    super.key,
    required this.activeAlias,
    required this.onAliasChanged,
    required this.onListingCreated,
    this.isSponsored = false,
  });

  static Future<void> show(
    BuildContext context, {
    required String activeAlias,
    required Function(String) onAliasChanged,
    required Function(MarketplaceItem) onListingCreated,
    bool isSponsored = false,
  }) {
    return Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(
        builder: (ctx) => CreateListingDialog(
          activeAlias: activeAlias,
          onAliasChanged: onAliasChanged,
          onListingCreated: onListingCreated,
          isSponsored: isSponsored,
        ),
      ),
    );
  }

  @override
  State<CreateListingDialog> createState() => _CreateListingDialogState();
}

class _CreateListingDialogState extends State<CreateListingDialog> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _priceController = TextEditingController(text: '0.00');
  final _locationDetailController = TextEditingController();

  // Reference Social Links
  final _socialLinkInputController = TextEditingController();
  final List<String> _socialLinks = [];

  // Pending images & video link
  final List<PickedImageData> _pendingImages = [];
  final _videoUrlController = TextEditingController();

  String _selectedCategory = 'comida_postres';
  String _selectedSede = 'todas';
  String _selectedBuilding = '';
  String _selectedFacultad = 'todas';
  String _selectedLocationLabel = '';

  bool _isFree = false;
  bool _isSubmitting = false;
  bool _isPickingImage = false;
  bool _isLoadingProfile = true;
  UserProfile? _userProfile;
  MarketplaceSellerStatus? _sellerStatus;

  @override
  void initState() {
    super.initState();
    _loadUserProfile();
    _loadSellerStatus();
  }

  Future<void> _loadSellerStatus() async {
    try {
      final status = await MarketplaceService.fetchMyStatus();
      if (mounted && status != null) {
        setState(() => _sellerStatus = status);
      }
    } catch (_) {}
  }

  Future<void> _loadUserProfile() async {
    final prof = await LocalStorageService.getUserProfile();
    if (mounted) {
      setState(() {
        _userProfile = prof;
        _isLoadingProfile = false;
      });
    }
  }

  bool get _hasConfiguredContactChannel =>
      _userProfile?.hasContactChannel ?? false;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _priceController.dispose();
    _locationDetailController.dispose();
    _socialLinkInputController.dispose();
    _videoUrlController.dispose();
    super.dispose();
  }

  int get _maxImages =>
      _sellerStatus?.maxImagesPerItem ?? (widget.isSponsored ? 3 : 2);

  bool get _isQuotaExceeded =>
      _sellerStatus != null &&
      !_sellerStatus!.isUnlimited &&
      _sellerStatus!.activeItems >= _sellerStatus!.maxActiveItems;

  Future<void> _pickImage() async {
    if (_pendingImages.length >= _maxImages) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.isSponsored
                ? 'Límite de $_maxImages imágenes alcanzado para patrocinadores.'
                : 'Límite de $_maxImages imágenes alcanzado para publicaciones regulares.',
          ),
        ),
      );
      return;
    }

    setState(() => _isPickingImage = true);

    try {
      final picked = await StorageService.pickSingleImageWithPreview();
      if (picked != null && mounted) {
        setState(() {
          _pendingImages.add(picked);
        });
      }
    } on StorageUploadException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo cargar la imagen.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isPickingImage = false);
    }
  }

  void _addSocialLink() {
    final text = _socialLinkInputController.text.trim();
    if (text.isEmpty) return;
    if (!text.startsWith('http://') && !text.startsWith('https://')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El enlace debe iniciar con https://')),
      );
      return;
    }
    setState(() {
      _socialLinks.add(text);
      _socialLinkInputController.clear();
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    // Verify at least one contact channel configured in profile
    final whatsapp = _userProfile?.contactWhatsapp?.trim();
    final instagram = _userProfile?.contactInstagram?.trim();
    final messenger = _userProfile?.contactMessenger?.trim();
    final telegram = _userProfile?.contactTelegram?.trim();

    final hasWhatsapp = whatsapp != null && whatsapp.isNotEmpty;
    final hasInstagram = instagram != null && instagram.isNotEmpty;
    final hasMessenger = messenger != null && messenger.isNotEmpty;
    final hasTelegram = telegram != null && telegram.isNotEmpty;

    if (!hasWhatsapp && !hasInstagram && !hasMessenger && !hasTelegram) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Debes configurar al menos un canal de contacto en tu perfil.',
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final cooldownRemaining = await PublishCooldownService.remainingCooldown(
      'listing',
    );
    if (cooldownRemaining != null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              PublishCooldownService.formatCooldownMessage(cooldownRemaining),
            ),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    setState(() => _isSubmitting = true);

    final priceVal = _isFree
        ? 0.0
        : (double.tryParse(_priceController.text.trim()) ?? 0.0);

    try {
      final List<String> uploadedUrls = [];
      for (final item in _pendingImages) {
        final url = await StorageService.uploadImageFile(
          item.file,
          folder: 'listings',
          preloadedBytes: item.bytes,
          throwOnError: true,
        );
        if (url != null && url.isNotEmpty) {
          uploadedUrls.add(url);
        }
      }

      final created = await MarketplaceService.createListing(
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim(),
        price: priceVal,
        isFree: _isFree || priceVal <= 0.0,
        category: _selectedCategory,
        facultad: _selectedFacultad,
        sede: _selectedSede,
        buildingCode: _selectedBuilding,
        locationDetail: _locationDetailController.text.trim(),
        contactWhatsapp: hasWhatsapp ? whatsapp : null,
        contactInstagram: hasInstagram ? instagram : null,
        contactMessenger: hasMessenger ? messenger : null,
        contactTelegram: hasTelegram ? telegram : null,
        socialLinks: _socialLinks,
        imageUrls: uploadedUrls,
        videoUrl: _videoUrlController.text.trim().isNotEmpty
            ? _videoUrlController.text.trim()
            : null,
        authorAlias: widget.activeAlias,
      );

      if (mounted) {
        setState(() => _isSubmitting = false);
        if (created != null) {
          widget.onListingCreated(created);
          Navigator.of(context).pop();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                '¡Publicación creada exitosamente en el Marketplace!',
              ),
              backgroundColor: ZanateColors.zanateBlack,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Error al crear la publicación. Revisa los datos.'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } on MarketplaceException catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: Colors.red.shade700,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        final msg = e is StateError
            ? e.toString().replaceFirst('Bad state: ', '')
            : (e.toString().startsWith('Exception: ')
                ? e.toString().replaceFirst('Exception: ', '')
                : 'No se pudo publicar el anuncio. Revisa tu conexión e inténtalo de nuevo.');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: Colors.red.shade700,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    }
  }

  InputDecoration _zanateInput(
    bool isDark, {
    required String labelText,
    String? hintText,
    String? prefixText,
    Widget? prefixIcon,
  }) {
    final focusColor = ZanateColors.focusBorder(isDark);
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      prefixText: prefixText,
      prefixIcon: prefixIcon,
      filled: true,
      fillColor: ZanateColors.surface(isDark),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: focusColor, width: 1.6),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isMobile = Responsive.isMobile(context);
    final scaffoldBg = ZanateColors.bg(isDark);
    final borderColor = ZanateColors.border(isDark);
    final primaryText = ZanateColors.textPrimary(isDark);
    final secondaryText = ZanateColors.textMuted(isDark);

    Widget content = Form(
      key: _formKey,
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: isMobile ? 18 : 28,
          vertical: isMobile ? 16 : 24,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              // Selector visual drásticamente diferenciado (Identidad en Marketplace)
              IdentityBadgeChip(
                mode: IdentityMode.marketplaceVerified,
                displayName: widget.activeAlias,
                carne: null,
                isVerified: _userProfile?.isCarneVerified ?? false,
                onSwitchIdentity: () {
                  if (_userProfile != null) {
                    CarneValidationModal.show(
                      context,
                      currentProfile: _userProfile!,
                      onProfileUpdated: (updated) {
                        setState(() {
                          _userProfile = updated;
                        });
                      },
                    );
                  }
                },
              ),

              // Tarjeta de límites del plan (UX-MKT-012)
              if (_sellerStatus != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: _isQuotaExceeded
                        ? const Color(0xFFEF4444).withValues(alpha: 0.1)
                        : ZanateColors.pill(isDark),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _isQuotaExceeded
                            ? PhosphorIconsBold.warning
                            : PhosphorIconsRegular.sparkle,
                        size: 16,
                        color: _isQuotaExceeded
                            ? const Color(0xFFEF4444)
                            : ZanateColors.focusBorder(isDark),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _isQuotaExceeded
                              ? 'Alcanzaste el máximo de ${_sellerStatus!.maxActiveItems} publicaciones activas de tu plan.'
                              : 'Plan ${_sellerStatus!.planName} · ${_sellerStatus!.isUnlimited ? "Publicaciones ilimitadas" : "${_sellerStatus!.activeItems}/${_sellerStatus!.maxActiveItems} publicaciones"} · hasta $_maxImages imágenes',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: _isQuotaExceeded
                                ? const Color(0xFFDC2626)
                                : primaryText,
                          ),
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 32),
                        ),
                        onPressed: () => MarketplacePlansSheet.show(context),
                        child: Text(
                          _isQuotaExceeded ? 'Mejorar plan' : 'Planes',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: ZanateColors.focusBorder(isDark),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Aviso de vigencia de 14 días en plan free
              if (_sellerStatus == null || _sellerStatus!.planId == 'free') ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      PhosphorIconsRegular.clockCountdown,
                      size: 13,
                      color: primaryText,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Esta publicación se pausará automáticamente a los 14 días.',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: primaryText,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 16),
              Container(height: 0.8, color: borderColor),
              const SizedBox(height: 18),

              // Category & Free Toggle
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: isMobile ? double.infinity : 260,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () async {
                        final cats = USACConstants.marketplaceCategories
                            .where((c) => c.id != 'todos')
                            .toList();
                        final picked = await showModalBottomSheet<String>(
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
                                    MediaQuery.sizeOf(sheetContext).height *
                                    0.65,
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
                                      'Categoría',
                                      style: GoogleFonts.outfit(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: primaryText,
                                      ),
                                    ),
                                  ),
                                  Flexible(
                                    child: ListView.builder(
                                      shrinkWrap: true,
                                      itemCount: cats.length,
                                      itemBuilder: (ctx, idx) {
                                        final cat = cats[idx];
                                        final isSelected =
                                            cat.id == _selectedCategory;
                                        return ListTile(
                                          title: Text(
                                            cat.label,
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: isSelected
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                              color: primaryText,
                                            ),
                                          ),
                                          trailing: isSelected
                                              ? Icon(
                                                  PhosphorIconsBold.check,
                                                  size: 18,
                                                  color: ZanateColors.focusBorder(
                                                    isDark,
                                                  ),
                                                )
                                              : null,
                                          onTap: () => Navigator.of(
                                            sheetContext,
                                          ).pop(cat.id),
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        );
                        if (picked != null && mounted) {
                          setState(() => _selectedCategory = picked);
                        }
                      },
                      child: InputDecorator(
                        decoration: _zanateInput(
                          isDark,
                          labelText: 'Categoría',
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                USACConstants.marketplaceCategories
                                    .firstWhere(
                                      (c) => c.id == _selectedCategory,
                                      orElse: () => USACConstants
                                          .marketplaceCategories
                                          .first,
                                    )
                                    .label,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: primaryText,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Icon(
                              PhosphorIconsRegular.caretDown,
                              size: 16,
                              color: secondaryText,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Free toggle
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Checkbox(
                        value: _isFree,
                        activeColor: ZanateColors.ctaBg(
                          Theme.of(context).brightness == Brightness.dark,
                        ),
                        checkColor: ZanateColors.ctaFg(
                          Theme.of(context).brightness == Brightness.dark,
                        ),
                        onChanged: (val) {
                          setState(() {
                            _isFree = val ?? false;
                            if (_isFree) _priceController.text = '0.00';
                          });
                        },
                      ),
                      const Text(
                        'Aporte o tutoría GRATUITA',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 12),

              // Title
              TextFormField(
                controller: _titleController,
                decoration: _zanateInput(
                  isDark,
                  labelText: 'Título del producto o servicio',
                  hintText: 'Ej. Pastel de Zanahoria / Tutoría de Física 1',
                ),
                validator: (val) {
                  if (val == null || val.trim().length < 4) {
                    return 'Ingresa un título de al menos 4 caracteres.';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 12),

              // Price
              if (!_isFree) ...[
                TextFormField(
                  controller: _priceController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: _zanateInput(
                    isDark,
                    labelText: 'Precio en Quetzales',
                    hintText: '15.00',
                    prefixText: 'Q ',
                  ),
                  validator: (val) {
                    if (!_isFree) {
                      final num = double.tryParse(val ?? '');
                      if (num == null || num < 0) return 'Precio inválido';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
              ],

              // Botón para configurar canales de contacto solo si no hay ninguno configurado
              if (!_isLoadingProfile && !_hasConfiguredContactChannel) ...[
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: primaryText,
                    backgroundColor: ZanateColors.surface(isDark),
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 13,
                    ),
                    minimumSize: const Size(double.infinity, 48),
                  ),
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ProfileScreen(
                          activeAlias: widget.activeAlias,
                          onAliasChanged: widget.onAliasChanged,
                          isDarkMode: isDark,
                        ),
                      ),
                    );
                    await _loadUserProfile();
                  },
                  icon: Icon(
                    PhosphorIconsRegular.addressBook,
                    size: 18,
                    color: primaryText,
                  ),
                  label: const Text(
                    'Configurar canales de contacto',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Ubicación de entrega seleccionada en el mapa (opcional)
              Text(
                'Ubicación de entrega · Opcional',
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: primaryText,
                ),
              ),
              const SizedBox(height: 8),

              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () async {
                  final selection = await MarketplaceLocationPickerDialog.show(
                    context,
                    initialSedeId: _selectedSede,
                    initialFacultadId: _selectedFacultad,
                    initialBuildingCode:
                        _selectedBuilding.isEmpty ? 'todos' : _selectedBuilding,
                    allowClearAll: true,
                  );
                  if (selection != null && mounted) {
                    setState(() {
                      final isCleared =
                          selection.sedeId == 'todas' &&
                          (selection.buildingCode == 'todos' ||
                              selection.buildingCode.isEmpty);
                      if (isCleared) {
                        _selectedSede = 'todas';
                        _selectedFacultad = 'todas';
                        _selectedBuilding = '';
                        _selectedLocationLabel = '';
                      } else {
                        _selectedSede = selection.sedeId;
                        _selectedFacultad = selection.facultadId;
                        _selectedBuilding = selection.buildingCode == 'todos'
                            ? ''
                            : selection.buildingCode;
                        _selectedLocationLabel = selection.label;
                      }
                    });
                  }
                },
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: ZanateColors.surface(isDark),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: ZanateColors.zanateEyeYellow
                              .withValues(alpha: 0.24),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          PhosphorIconsFill.mapTrifold,
                          size: 18,
                          color: isDark
                              ? ZanateColors.zanateEyeYellow
                              : ZanateColors.zanateBlack,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Elegir ubicación en el mapa',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: ZanateColors.textMuted(isDark),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _selectedLocationLabel.isNotEmpty
                                  ? _selectedLocationLabel
                                  : 'Sin ubicación específica · A coordinar',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: _selectedLocationLabel.isNotEmpty
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: _selectedLocationLabel.isNotEmpty
                                    ? primaryText
                                    : secondaryText,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_selectedLocationLabel.isNotEmpty)
                        IconButton(
                          tooltip: 'Quitar ubicación',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            PhosphorIconsRegular.x,
                            size: 16,
                            color: ZanateColors.textMuted(isDark),
                          ),
                          onPressed: () {
                            setState(() {
                              _selectedSede = 'todas';
                              _selectedFacultad = 'todas';
                              _selectedBuilding = '';
                              _selectedLocationLabel = '';
                            });
                          },
                        )
                      else ...[
                        const SizedBox(width: 8),
                        Icon(
                          PhosphorIconsRegular.caretRight,
                          size: 16,
                          color: ZanateColors.textMuted(isDark),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 10),

              TextFormField(
                controller: _locationDetailController,
                decoration: _zanateInput(
                  isDark,
                  labelText: 'Punto específico / Horario de entrega',
                  hintText: 'Ej. Frente a cafetería entre 11:00 y 13:00 hrs.',
                  prefixIcon: const Padding(
                    padding: EdgeInsets.all(12),
                    child: PhosphorIcon(PhosphorIconsRegular.mapPin, size: 18),
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Description
              TextFormField(
                controller: _descriptionController,
                maxLines: 3,
                decoration: _zanateInput(
                  isDark,
                  labelText: 'Descripción detallada',
                  hintText:
                      'Indica sabores, temas de la tutoría, estado del libro o especificaciones...',
                ),
                validator: (val) {
                  if (val == null || val.trim().length < 10) {
                    return 'Agrega una descripción de al menos 10 caracteres.';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 14),

              // Image Upload to Bucket
              Text(
                widget.isSponsored
                    ? 'Fotos de Patrocinador · Hasta 3 imágenes'
                    : 'Foto del Producto o Servicio',
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: primaryText,
                ),
              ),
              const SizedBox(height: 6),

              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ..._pendingImages.map(
                    (item) => Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: 70,
                            height: 70,
                            color: ZanateColors.surface(isDark),
                            child: Image.memory(
                              item.bytes,
                              width: 70,
                              height: 70,
                              fit: BoxFit.cover,
                              cacheWidth: resolveImageCacheExtent(context, 70),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 2,
                          right: 2,
                          child: InkWell(
                            onTap: _isSubmitting
                                ? null
                                : () => setState(
                                      () => _pendingImages.remove(item),
                                    ),
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: const PhosphorIcon(
                                PhosphorIconsRegular.x,
                                size: 12,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_pendingImages.length < _maxImages)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: primaryText,
                        backgroundColor: ZanateColors.surface(isDark),
                        side: BorderSide.none,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                      ),
                      onPressed: (_isPickingImage || _isSubmitting)
                          ? null
                          : _pickImage,
                      icon: _isPickingImage
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : PhosphorIcon(
                              PhosphorIconsRegular.image,
                              size: 18,
                              color: primaryText,
                            ),
                      label: Text(
                        _isPickingImage ? 'Cargando...' : 'Elegir Foto',
                      ),
                    ),
                ],
              ),

              const SizedBox(height: 14),

              // Reference Social Links
              Text(
                'Publicaciones de Referencia en Redes Sociales',
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: primaryText,
                ),
              ),
              const SizedBox(height: 6),

              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _socialLinkInputController,
                      decoration: _zanateInput(
                        isDark,
                        labelText: 'Enlace de publicación',
                        hintText: 'https://instagram.com/p/...',
                        prefixIcon: const Padding(
                          padding: EdgeInsets.all(12),
                          child: PhosphorIcon(PhosphorIconsRegular.link, size: 18),
                        ),
                      ),
                      onSubmitted: (_) => _addSocialLink(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    style: IconButton.styleFrom(
                      backgroundColor: ZanateColors.pill(isDark),
                      foregroundColor: primaryText,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const PhosphorIcon(PhosphorIconsBold.plus, size: 18),
                    tooltip: 'Fijar enlace',
                    onPressed: _addSocialLink,
                  ),
                ],
              ),

              if (_socialLinks.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: _socialLinks
                      .map(
                        (link) => Chip(
                          label: Text(
                            link,
                            style: const TextStyle(fontSize: 11),
                          ),
                          deleteIcon: const PhosphorIcon(
                            PhosphorIconsRegular.x,
                            size: 13,
                          ),
                          onDeleted: () =>
                              setState(() => _socialLinks.remove(link)),
                        ),
                      )
                      .toList(),
                ),
              ],

              // Video URL (if allowVideo or sponsored)
              if (_sellerStatus?.allowVideo == true || widget.isSponsored) ...[
                const SizedBox(height: 14),
                TextFormField(
                  controller: _videoUrlController,
                  decoration: _zanateInput(
                    isDark,
                    labelText: 'Enlace de Video Promocional',
                    hintText: 'https://youtube.com/watch?v=...',
                    prefixIcon: const Padding(
                      padding: EdgeInsets.all(12),
                      child: PhosphorIcon(
                        PhosphorIconsRegular.playCircle,
                        size: 18,
                      ),
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 16),

              // Disclaimer
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: ZanateColors.zanateEyeYellow.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'Nota: Toda compra, venta o asesoría se coordina directamente entre estudiantes de forma voluntaria. La plataforma no maneja dinero.',
                  style: TextStyle(
                    color: isDark
                        ? const Color(0xFFFDE68A)
                        : ZanateColors.zanateBlack,
                    fontSize: 11.5,
                    height: 1.35,
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // Action Buttons
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: secondaryText,
                      ),
                      onPressed: _isSubmitting
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: const Text(
                        'Cancelar',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _isQuotaExceeded
                            ? ZanateColors.zanateEyeYellow
                            : (isDark
                                ? ZanateColors.zanateEyeYellow
                                : ZanateColors.zanateBlack),
                        foregroundColor: _isQuotaExceeded
                            ? ZanateColors.zanateBlack
                            : (isDark
                                ? ZanateColors.zanateBlack
                                : Colors.white),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 13,
                        ),
                      ),
                      onPressed: _isSubmitting
                          ? null
                          : (_isQuotaExceeded
                              ? () => MarketplacePlansSheet.show(context)
                              : _submit),
                      icon: _isSubmitting
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: ZanateColors.ctaFg(
                                  Theme.of(context).brightness ==
                                      Brightness.dark,
                                ),
                              ),
                            )
                          : Icon(
                              _isQuotaExceeded
                                  ? PhosphorIconsBold.sparkle
                                  : PhosphorIconsBold.paperPlaneTilt,
                              size: 16,
                            ),
                      label: Text(
                        _isSubmitting
                            ? 'Publicando...'
                            : (_isQuotaExceeded
                                ? 'Mejorar plan'
                                : 'Publicar Anuncio'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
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
            'Publicar Producto o Servicio',
            style: GoogleFonts.outfit(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: primaryText,
            ),
          ),
        ),
        body: SafeArea(child: content),
      ),
    );
  }
}
