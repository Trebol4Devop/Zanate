import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../shared/widgets/zanate_images.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:video_player/video_player.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/categories.dart';
import '../../../core/constants/zanate_colors.dart';
import '../../../core/models/post.dart';
import '../../../core/services/forum_service.dart';
import '../../../core/services/publish_cooldown_service.dart';
import '../../../core/services/storage_service.dart';
import '../../shared/widgets/media_upload_vessel.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/responsive.dart';
import '../../legal/widgets/terms_consent_modal.dart';
import '../../../core/services/profile_service.dart';
import '../../shared/widgets/auth_modal.dart';
import '../../shared/widgets/gif_picker_modal.dart';
import '../../shared/widgets/zanate_ui.dart';
import '../models/discord_forum_models.dart';

class CreatePostDialog extends StatefulWidget {
  final String activeAlias;
  final Post? quotedPost;
  final Function(String newAlias) onAliasChanged;
  final Function(Post newPost) onPostCreated;
  final String? initialCategory;
  final String? initialCarrera;
  final String? initialFacultad;
  final String? serverName;
  final String? channelName;
  final String? initialServerId;
  final List<ForumChannel>? availableChannels;
  final List<ForumFaculty>? availableFaculties;

  const CreatePostDialog({
    super.key,
    required this.activeAlias,
    this.quotedPost,
    required this.onAliasChanged,
    required this.onPostCreated,
    this.initialCategory,
    this.initialCarrera,
    this.initialFacultad,
    this.serverName,
    this.channelName,
    this.initialServerId,
    this.availableChannels,
    this.availableFaculties,
  });

  static Future<void> show(
    BuildContext context, {
    required String activeAlias,
    Post? quotedPost,
    required Function(String) onAliasChanged,
    required Function(Post) onPostCreated,
    String? initialCategory,
    String? initialCarrera,
    String? initialFacultad,
    String? serverName,
    String? channelName,
    String? initialServerId,
    List<ForumChannel>? availableChannels,
    List<ForumFaculty>? availableFaculties,
  }) {
    return Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(
        builder: (ctx) => CreatePostDialog(
          activeAlias: activeAlias,
          quotedPost: quotedPost,
          onAliasChanged: onAliasChanged,
          onPostCreated: onPostCreated,
          initialCategory: initialCategory,
          initialCarrera: initialCarrera,
          initialFacultad: initialFacultad,
          serverName: serverName,
          channelName: channelName,
          initialServerId: initialServerId,
          availableChannels: availableChannels,
          availableFaculties: availableFaculties,
        ),
      ),
    );
  }

  @override
  State<CreatePostDialog> createState() => _CreatePostDialogState();
}

class _CreatePostDialogState extends State<CreatePostDialog> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();

  PickedImageData? _pendingImage;
  PickedVideoData? _pendingVideo;
  String? _selectedGifUrl;
  bool _isPickingMedia = false;

  bool _showPollForm = false;
  final _pollQuestionController = TextEditingController();
  final List<TextEditingController> _pollOptionControllers = [
    TextEditingController(),
    TextEditingController(),
  ];

  late String _selectedCategory;
  late String _selectedFacultad;
  late String _selectedCarrera;
  late String _authorAlias;
  bool _isSubmitting = false;
  double? _uploadProgress;
  String _uploadLabel = 'Publicando';
  bool _isEphemeral = false;

  bool get _canSelectCarrera =>
      widget.initialFacultad != null &&
      widget.initialFacultad != 'todas' &&
      (widget.initialCarrera == null || widget.initialCarrera == 'todas');

  List<ForumCareerItem> get _availableCareers {
    final sourceFaculties =
        widget.availableFaculties ?? ForumFaculty.defaultFaculties;
    final fac = sourceFaculties.cast<ForumFaculty?>().firstWhere(
      (f) => f?.id == _selectedFacultad,
      orElse: () => ForumFaculty.findByFacultadId(_selectedFacultad),
    );
    return fac?.careers.where((c) => c.id != 'todas').toList() ?? [];
  }

  List<ForumChannel> get _selectableChannels {
    final raw = widget.availableChannels ?? ForumChannel.defaultChannels;
    final seen = <String>{};
    final result = <ForumChannel>[];
    for (final ch in raw) {
      if (ch.isSpecial) continue;
      if (seen.add(ch.categoryId)) {
        result.add(ch);
      }
    }
    return result.isNotEmpty
        ? result
        : ForumChannel.defaultChannels.where((c) => !c.isSpecial).toList();
  }

  @override
  void initState() {
    super.initState();
    _authorAlias = widget.activeAlias;
    _selectedCategory =
        (widget.initialCategory != null &&
            widget.initialCategory != 'general' &&
            widget.initialCategory != 'bookmarks')
        ? widget.initialCategory!
        : 'todos';
    _selectedFacultad = widget.initialFacultad ?? '08';
    _selectedCarrera = widget.initialCarrera ?? 'todas';

    final careers = _availableCareers;
    if (_canSelectCarrera && careers.isNotEmpty) {
      if (!careers.any((c) => c.id == _selectedCarrera)) {
        _selectedCarrera = careers.first.id;
      }
    }

    if (widget.quotedPost != null) {
      _titleController.text = 'Re: ${widget.quotedPost!.title}';
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    _pollQuestionController.dispose();
    for (var c in _pollOptionControllers) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _canSelectChannel {
    if (widget.channelName != null &&
        widget.channelName!.isNotEmpty &&
        widget.channelName != 'todos-los-temas') {
      return false;
    }
    return widget.initialCategory == null ||
        widget.initialCategory == 'todos' ||
        widget.initialCategory == 'general';
  }

  String get _channelLabel {
    if (widget.channelName != null &&
        widget.channelName!.isNotEmpty &&
        widget.channelName != 'todos-los-temas') {
      return widget.channelName!;
    }
    final dynamicMatch = _selectableChannels.where(
      (c) => c.categoryId == _selectedCategory,
    );
    if (dynamicMatch.isNotEmpty) {
      return dynamicMatch.first.label;
    }
    final cat = USACConstants.forumCategories.firstWhere(
      (c) => c.id == _selectedCategory,
      orElse: () => USACConstants.forumCategories.first,
    );
    return cat.label;
  }

  String get _serverLabel {
    if (widget.serverName != null && widget.serverName!.isNotEmpty) {
      return widget.serverName!;
    }
    final sourceFaculties =
        widget.availableFaculties ?? ForumFaculty.defaultFaculties;
    if (_selectedCarrera != 'todas') {
      for (final fac in sourceFaculties) {
        for (final c in fac.careers) {
          if (c.id == _selectedCarrera) return c.name;
        }
      }
      for (var fac in USACConstants.facultades) {
        final carreras = fac['carreras'] as List<dynamic>? ?? [];
        for (var c in carreras) {
          if (c['id'] == _selectedCarrera) return c['nombre'] as String;
        }
      }
    }
    if (_selectedFacultad != 'todas') {
      final loadedFac = sourceFaculties.cast<ForumFaculty?>().firstWhere(
        (f) => f?.id == _selectedFacultad,
        orElse: () => null,
      );
      if (loadedFac != null) return loadedFac.name;
      final fac = USACConstants.facultades.firstWhere(
        (f) => f['id'] == _selectedFacultad,
        orElse: () => USACConstants.facultades.first,
      );
      return fac['nombre'] as String? ?? 'Campus Central';
    }
    return 'Campus Central';
  }

  Future<void> _pickImage() async {
    setState(() => _isPickingMedia = true);

    try {
      final picked = await StorageService.pickSingleImageWithPreview();
      if (picked != null && mounted) {
        setState(() {
          _pendingImage = picked;
          _pendingVideo = null;
          _selectedGifUrl = null;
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
      if (mounted) setState(() => _isPickingMedia = false);
    }
  }

  Future<void> _pickVideo() async {
    setState(() => _isPickingMedia = true);

    try {
      final picked = await StorageService.pickSingleVideo();
      if (picked != null && mounted) {
        setState(() {
          _pendingVideo = picked;
          _pendingImage = null;
          _selectedGifUrl = null;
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
          const SnackBar(content: Text('No se pudo cargar el video.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isPickingMedia = false);
    }
  }

  void _addPollOption() {
    if (_pollOptionControllers.length < 5) {
      setState(() {
        _pollOptionControllers.add(TextEditingController());
      });
    }
  }

  void _removePollOption(int index) {
    if (_pollOptionControllers.length > 2) {
      setState(() {
        _pollOptionControllers.removeAt(index).dispose();
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    FocusScope.of(context).unfocus();
    final hasUploadMedia = _pendingImage != null || _pendingVideo != null;
    if (hasUploadMedia) {
      setState(() {
        _isSubmitting = true;
        _uploadProgress = 0.05;
        _uploadLabel = 'Publicando';
      });
      await Future<void>.delayed(const Duration(milliseconds: 120));
      if (!mounted) return;
    }

    if (SupabaseConfig.isConfigured) {
      if (!SupabaseService.isAuthenticated) {
        if (hasUploadMedia) {
          setState(() {
            _isSubmitting = false;
            _uploadProgress = null;
          });
        }
        AuthModal.show(
          context,
          title: 'Inicia Sesión para Publicar',
          subtitle:
              'Para crear consultas o citar posts en el foro universitario, debes iniciar sesión.',
          onAuthenticated: () => _submit(),
        );
        return;
      }

      final hasAccepted = await ProfileService.hasAcceptedTerms();
      if (!hasAccepted) {
        if (!mounted) return;
        if (hasUploadMedia) {
          setState(() {
            _isSubmitting = false;
            _uploadProgress = null;
          });
        }
        final accepted = await TermsConsentModal.show(context);
        if (!accepted) return;
        if (hasUploadMedia && mounted) {
          setState(() {
            _isSubmitting = true;
            _uploadProgress = 0.05;
            _uploadLabel = 'Publicando';
          });
        }
      }
    }

    final cooldownRemaining = await PublishCooldownService.remainingCooldown(
      'post',
    );
    if (cooldownRemaining != null) {
      if (mounted) {
        if (hasUploadMedia) {
          setState(() {
            _isSubmitting = false;
            _uploadProgress = null;
          });
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              PublishCooldownService.formatCooldownMessage(cooldownRemaining),
            ),
          ),
        );
      }
      return;
    }

    if (!hasUploadMedia && mounted) {
      setState(() => _isSubmitting = true);
    }

    try {
      String? uploadedImageUrl;
      String? uploadedVideoUrl;

      void updateUploadProgress(double p) {
        if (!mounted) return;
        final clamped = p.clamp(0.0, 1.0);
        final current = _uploadProgress ?? 0.0;
        if (clamped > current) {
          setState(() => _uploadProgress = clamped);
        }
      }

      if (_pendingImage != null) {
        uploadedImageUrl = await StorageService.uploadImageFile(
          _pendingImage!.file,
          folder: 'forum',
          preloadedBytes: _pendingImage!.bytes,
          throwOnError: true,
          onProgress: updateUploadProgress,
        );
      } else if (_pendingVideo != null) {
        uploadedVideoUrl = await StorageService.uploadVideoFile(
          _pendingVideo!.file,
          folder: 'forum_videos',
          onProgress: updateUploadProgress,
        );
      }
      if (mounted && _uploadProgress != null) {
        setState(() {
          _uploadProgress = 1.0;
          _uploadLabel = 'Publicando';
        });
      }

      String? pollQuestion;
      List<String>? pollOptions;

      if (_showPollForm) {
        pollQuestion = _pollQuestionController.text.trim().isNotEmpty
            ? _pollQuestionController.text.trim()
            : _titleController.text.trim();
        pollOptions = _pollOptionControllers
            .map((c) => c.text.trim())
            .where((text) => text.isNotEmpty)
            .toList();
      }

      final rawCarrera = _selectedCarrera.trim();
      final effectiveCarrera =
          (rawCarrera.isEmpty ||
              rawCarrera == 'general' ||
              rawCarrera == 'desmadre' ||
              rawCarrera == 'objetos_perdidos' ||
              rawCarrera == 'congresos_ingenieria' ||
              rawCarrera == 'becas' ||
              rawCarrera == 'empleos_practicas' ||
              rawCarrera == 'deportes' ||
              rawCarrera == 'arte_cultura' ||
              rawCarrera == 'eventos' ||
              rawCarrera == 'tramites' ||
              rawCarrera == 'compras_ventas')
          ? 'todas'
          : rawCarrera;
      final effectiveServerId = _canSelectCarrera
          ? _selectedCarrera
          : widget.initialServerId;

      final newPost = await ForumService.createPost(
        title: _titleController.text.trim(),
        content: _contentController.text.trim(),
        category: _selectedCategory,
        carrera: effectiveCarrera,
        forumServerId: effectiveServerId,
        authorAlias: _authorAlias,
        imageUrl: uploadedImageUrl,
        gifUrl: _selectedGifUrl,
        videoUrl: uploadedVideoUrl,
        quotedPostId: widget.quotedPost?.id,
        pollQuestion: _showPollForm ? pollQuestion : null,
        pollOptions: _showPollForm ? pollOptions : null,
        ephemeral: _isEphemeral,
      );

      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _uploadProgress = null;
        });
        if (newPost != null) {
          widget.onPostCreated(newPost);
          Navigator.of(context).pop();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Publicación creada exitosamente en el foro.'),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _uploadProgress = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e
                  .toString()
                  .replaceAll('Exception: ', '')
                  .replaceAll('AuthException: ', ''),
            ),
          ),
        );
      }
    }
  }

  Widget _buildChannelSelector(
    bool isDark,
    Color primaryTextColor,
    Color secondaryTextColor,
  ) {
    final channels = _selectableChannels;
    final selectedId = channels.any((c) => c.categoryId == _selectedCategory)
        ? _selectedCategory
        : channels.first.categoryId;
    final selectedChannel = channels.firstWhere(
      (c) => c.categoryId == selectedId,
      orElse: () => channels.first,
    );
    final selectedLabel = selectedChannel.label.replaceFirst(RegExp(r'^#+'), '').trim();

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () async {
        final picked = await showModalBottomSheet<String>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          backgroundColor: ZanateColors.card(isDark),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (sheetContext) {
            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.65,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                    child: Text(
                      'Canal',
                      style: GoogleFonts.outfit(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: primaryTextColor,
                      ),
                    ),
                  ),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: channels.length,
                      itemBuilder: (ctx, idx) {
                        final ch = channels[idx];
                        final cleanLabel = ch.label.replaceFirst(RegExp(r'^#+'), '').trim();
                        final isSelected = ch.categoryId == selectedId;
                        return ListTile(
                          title: Text(
                            cleanLabel,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                              color: primaryTextColor,
                            ),
                          ),
                          trailing: isSelected
                              ? Icon(
                                  PhosphorIconsBold.check,
                                  size: 18,
                                  color: ZanateColors.focusBorder(isDark),
                                )
                              : null,
                          onTap: () => Navigator.of(sheetContext).pop(ch.categoryId),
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
        decoration: _zanateInput(isDark, labelText: 'Canal'),
        child: Row(
          children: [
            Expanded(
              child: Text(
                selectedLabel,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: primaryTextColor,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(
              PhosphorIconsRegular.caretDown,
              size: 16,
              color: secondaryTextColor,
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _zanateInput(
    bool isDark, {
    required String labelText,
    String? hintText,
    Widget? prefixIcon,
    bool isDense = false,
    Color? fillColor,
  }) {
    final focusColor = ZanateColors.focusBorder(isDark);
    final labelColor = ZanateColors.textMuted(isDark);
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      prefixIcon: prefixIcon,
      isDense: isDense,
      labelStyle: TextStyle(color: labelColor),
      floatingLabelStyle: TextStyle(
        color: focusColor,
        fontWeight: FontWeight.w600,
      ),
      filled: true,
      fillColor: fillColor ?? ZanateColors.surface(isDark),
      contentPadding: EdgeInsets.symmetric(
        horizontal: 14,
        vertical: isDense ? 10 : 12,
      ),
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
    final bgFill = ZanateColors.surface(isDark);
    final borderColor = ZanateColors.border(isDark);
    final primaryTextColor = ZanateColors.textPrimary(isDark);
    final secondaryTextColor = ZanateColors.textMuted(isDark);
    final focusColor = ZanateColors.focusBorder(isDark);

    final pageTitle = widget.quotedPost != null
        ? 'Citar Publicación'
        : 'Nueva Consulta';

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

              // Quote preview banner if quoting a post
              if (widget.quotedPost != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: bgFill,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      PhosphorIcon(
                        PhosphorIconsRegular.quotes,
                        size: 20,
                        color: focusColor,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Citando a ${widget.quotedPost!.authorAlias}',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                                color: primaryTextColor,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.quotedPost!.title,
                              style: TextStyle(
                                fontSize: 12,
                                color: secondaryTextColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Canal y Servidor
              if (_canSelectChannel) ...[
                _buildChannelSelector(
                  isDark,
                  primaryTextColor,
                  secondaryTextColor,
                ),
              ] else ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: bgFill,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                Text(
                                  _channelLabel.replaceFirst(RegExp(r'^#+'), '').trim(),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                    color: primaryTextColor,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: ZanateColors.zanateEyeYellow
                                        .withValues(alpha: 0.25),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'Canal asignado',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: focusColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Servidor: $_serverLabel',
                              style: TextStyle(
                                fontSize: 11,
                                color: secondaryTextColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      PhosphorIcon(
                        PhosphorIconsRegular.lockSimple,
                        size: 16,
                        color: secondaryTextColor,
                      ),
                    ],
                  ),
                ),
              ],

              // Selector de carrera si aplica
              if (_canSelectCarrera && _availableCareers.isNotEmpty) ...[
                const SizedBox(height: 14),
                ZanateSelectorField<String>(
                  labelText: 'Carrera',
                  prefixIcon: PhosphorIconsRegular.graduationCap,
                  value: _selectedCarrera,
                  options: _availableCareers
                      .map(
                        (c) => ZanateSelectorOption<String>(
                          value: c.id,
                          label: c.name,
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    setState(() => _selectedCarrera = val);
                  },
                ),
              ],

              const SizedBox(height: 16),

              // Post Title
              TextFormField(
                controller: _titleController,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: primaryTextColor,
                ),
                decoration: _zanateInput(
                  isDark,
                  labelText: 'Título',
                  hintText: 'Ej. ¿Qué catedrático recomiendan?',
                ),
                validator: (val) {
                  if (val == null || val.trim().length < 3) {
                    return 'El título debe tener al menos 3 caracteres.';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 14),

              // Post Content
              TextFormField(
                controller: _contentController,
                maxLines: 4,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: primaryTextColor,
                ),
                decoration: _zanateInput(
                  isDark,
                  labelText: 'Descripción',
                  hintText: 'Escribe tu consulta o aporte...',
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Escribe una descripción.';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 16),

              // Media & Poll toolbar
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: primaryTextColor,
                      side: BorderSide.none,
                      backgroundColor: bgFill,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    onPressed: (_isPickingMedia || _isSubmitting)
                        ? null
                        : _pickImage,
                    icon: PhosphorIcon(
                      PhosphorIconsRegular.image,
                      size: 17,
                      color: focusColor,
                    ),
                    label: const Text(
                      'Foto',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: primaryTextColor,
                      side: BorderSide.none,
                      backgroundColor: bgFill,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    onPressed: (_isPickingMedia || _isSubmitting)
                        ? null
                        : _pickVideo,
                    icon: PhosphorIcon(
                      PhosphorIconsRegular.videoCamera,
                      size: 17,
                      color: focusColor,
                    ),
                    label: const Text(
                      'Video',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: primaryTextColor,
                      side: BorderSide.none,
                      backgroundColor: bgFill,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    onPressed: _isSubmitting
                        ? null
                        : () {
                            GifPickerModal.show(
                              context,
                              onGifSelected: (url) {
                                setState(() {
                                  _selectedGifUrl = url;
                                  _pendingImage = null;
                                  _pendingVideo = null;
                                });
                              },
                            );
                          },
                    icon: PhosphorIcon(
                      PhosphorIconsRegular.gif,
                      size: 17,
                      color: focusColor,
                    ),
                    label: const Text(
                      'GIF',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _showPollForm
                          ? ZanateColors.zanateBlack
                          : primaryTextColor,
                      side: _showPollForm
                          ? const BorderSide(color: ZanateColors.zanateEyeYellow)
                          : BorderSide.none,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      backgroundColor: _showPollForm
                          ? ZanateColors.zanateEyeYellow
                          : bgFill,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    onPressed: () =>
                        setState(() => _showPollForm = !_showPollForm),
                    icon: PhosphorIcon(
                      PhosphorIconsRegular.chartBar,
                      size: 17,
                      color: _showPollForm
                          ? ZanateColors.zanateBlack
                          : focusColor,
                    ),
                    label: Text(
                      'Encuesta',
                      style: TextStyle(
                        fontSize: 12,
                        color: _showPollForm
                            ? ZanateColors.zanateBlack
                            : primaryTextColor,
                        fontWeight: _showPollForm
                            ? FontWeight.w700
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),

              // Interactive Poll Creator Section (Zanate custom card)
              if (_showPollForm) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: bgFill,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: ZanateColors.zanateEyeYellow,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: const Center(
                              child: PhosphorIcon(
                                PhosphorIconsBold.chartBar,
                                size: 16,
                                color: ZanateColors.zanateBlack,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Crear encuesta',
                                  style: GoogleFonts.outfit(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                    color: primaryTextColor,
                                  ),
                                ),
                                Text(
                                  '${_pollOptionControllers.length} de 5 opciones',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: secondaryTextColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              PhosphorIconsRegular.x,
                              size: 18,
                              color: secondaryTextColor,
                            ),
                            tooltip: 'Quitar encuesta',
                            onPressed: () =>
                                setState(() => _showPollForm = false),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _pollQuestionController,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: primaryTextColor,
                        ),
                        decoration: _zanateInput(
                          isDark,
                          labelText: 'Pregunta',
                          hintText: 'Opcional',
                          isDense: true,
                          fillColor: ZanateColors.bg(isDark),
                        ),
                      ),
                      const SizedBox(height: 12),
                      ..._pollOptionControllers.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final ctrl = entry.value;
                        final letter = String.fromCharCode(65 + idx);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: [
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: ZanateColors.zanateEyeYellow
                                      .withValues(alpha: isDark ? 0.22 : 0.35),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Center(
                                  child: Text(
                                    letter,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: isDark
                                          ? ZanateColors.zanateEyeYellow
                                          : ZanateColors.zanateBlack,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextFormField(
                                  controller: ctrl,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    color: primaryTextColor,
                                  ),
                                  decoration: _zanateInput(
                                    isDark,
                                    labelText: 'Opción ${idx + 1}',
                                    hintText: 'Opción ${idx + 1}',
                                    isDense: true,
                                    fillColor: ZanateColors.bg(isDark),
                                  ),
                                ),
                              ),
                              if (_pollOptionControllers.length > 2)
                                IconButton(
                                  icon: Icon(
                                    PhosphorIconsRegular.trash,
                                    size: 18,
                                    color: Colors.red.shade400,
                                  ),
                                  onPressed: () => _removePollOption(idx),
                                ),
                            ],
                          ),
                        );
                      }),
                      if (_pollOptionControllers.length < 5)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: focusColor,
                              side: BorderSide(color: borderColor, width: 1.0),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                            ),
                            onPressed: _addPollOption,
                            icon: const Icon(PhosphorIconsBold.plus, size: 15),
                            label: const Text(
                              'Añadir opción',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],

              // Attached GIF Preview
              if (_selectedGifUrl != null) ...[
                const SizedBox(height: 14),
                Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: ZanateNetworkImage(
                        giphyPreviewUrl(_selectedGifUrl!),
                        width: double.infinity,
                        height: 160,
                        logicalWidth: MediaQuery.sizeOf(context).width.clamp(280.0, 560.0),
                        fit: BoxFit.cover,
                      ),
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: InkWell(
                        onTap: () => setState(() => _selectedGifUrl = null),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            shape: BoxShape.circle,
                          ),
                          child: PhosphorIcon(
                            PhosphorIconsRegular.x,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],

              // Attached Local Image Preview (ancho completo manteniendo proporción)
              if (_pendingImage != null) ...[
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 480),
                    child: Stack(
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              width: double.infinity,
                              color: ZanateColors.surface(isDark),
                              child: Image.memory(
                                _pendingImage!.bytes,
                                width: double.infinity,
                                fit: BoxFit.fitWidth,
                                cacheWidth: resolveImageCacheExtent(
                                  context,
                                  MediaQuery.sizeOf(context).width.clamp(280.0, 560.0),
                                  maxPhysicalExtent: 1200,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 8,
                          right: 8,
                          child: InkWell(
                            onTap: _isSubmitting
                                ? null
                                : () => setState(() => _pendingImage = null),
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                shape: BoxShape.circle,
                              ),
                              child: const PhosphorIcon(
                                PhosphorIconsRegular.x,
                                size: 16,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              // Attached Local Video Preview (se desmonta al subir para liberar el codec)
              if (_pendingVideo != null && _uploadProgress == null) ...[
                const SizedBox(height: 14),
                _PendingVideoPreview(
                  video: _pendingVideo!,
                  isDark: isDark,
                  bgFill: bgFill,
                  borderColor: borderColor,
                  primaryTextColor: primaryTextColor,
                  secondaryTextColor: secondaryTextColor,
                  isSubmitting: _isSubmitting,
                  onRemove: () => setState(() => _pendingVideo = null),
                ),
              ],

              const SizedBox(height: 14),

              // Tarjeta para post efímero (La Pizarra Nocturna)
              Material(
                color: bgFill,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: _isEphemeral
                      ? const BorderSide(
                          color: ZanateColors.zanateEyeYellow,
                          width: 1.4,
                        )
                      : BorderSide.none,
                ),
                child: SwitchListTile.adaptive(
                  value: _isEphemeral,
                  activeTrackColor: ZanateColors.ctaBg(isDark),
                  onChanged: (val) => setState(() => _isEphemeral = val),
                  title: Text(
                    'Desaparece en 24 horas',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: primaryTextColor,
                    ),
                  ),
                  secondary: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: _isEphemeral
                          ? ZanateColors.zanateEyeYellow.withValues(alpha: 0.28)
                          : borderColor.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: PhosphorIcon(
                      PhosphorIconsRegular.moonStars,
                      color: _isEphemeral
                          ? (isDark
                              ? ZanateColors.zanateEyeYellow
                              : ZanateColors.zanateBlack)
                          : secondaryTextColor,
                      size: 20,
                    ),
                  ),
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 2,
                  ),
                ),
              ),

              const SizedBox(height: 22),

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
                        foregroundColor: secondaryTextColor,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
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
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        backgroundColor: isDark
                            ? ZanateColors.zanateEyeYellow
                            : ZanateColors.zanateBlack,
                        foregroundColor: isDark
                            ? ZanateColors.zanateBlack
                            : Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 13,
                        ),
                      ),
                      onPressed: _isSubmitting ? null : _submit,
                      icon: _isSubmitting
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: isDark
                                    ? ZanateColors.zanateBlack
                                    : Colors.white,
                              ),
                            )
                          : PhosphorIcon(
                              PhosphorIconsBold.paperPlaneTilt,
                              size: 16,
                              color: isDark
                                  ? ZanateColors.zanateBlack
                                  : Colors.white,
                            ),
                      label: Text(
                        _isSubmitting ? 'Publicando...' : 'Publicar',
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

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        backgroundColor: scaffoldBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: PhosphorIcon(
            PhosphorIconsBold.caretLeft,
            color: primaryTextColor,
            size: 22,
          ),
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
        ),
        title: Text(
          pageTitle,
          style: GoogleFonts.outfit(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: primaryTextColor,
          ),
        ),
      ),
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            content,
            if (_uploadProgress != null)
              Positioned.fill(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.72),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 32,
                        vertical: 28,
                      ),
                      decoration: BoxDecoration(
                        color: ZanateColors.card(isDark),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: MediaUploadVessel(
                        progress: _uploadProgress!,
                        label: _uploadLabel,
                        size: 112,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PendingVideoPreview extends StatefulWidget {
  final PickedVideoData video;
  final bool isDark;
  final Color bgFill;
  final Color borderColor;
  final Color primaryTextColor;
  final Color secondaryTextColor;
  final bool isSubmitting;
  final VoidCallback onRemove;

  const _PendingVideoPreview({
    required this.video,
    required this.isDark,
    required this.bgFill,
    required this.borderColor,
    required this.primaryTextColor,
    required this.secondaryTextColor,
    required this.isSubmitting,
    required this.onRemove,
  });

  @override
  State<_PendingVideoPreview> createState() => _PendingVideoPreviewState();
}

class _PendingVideoPreviewState extends State<_PendingVideoPreview> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    _initPreview();
  }

  @override
  void didUpdateWidget(covariant _PendingVideoPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.video.file.path != widget.video.file.path) {
      _disposePreview();
      _initPreview();
    }
  }

  Future<void> _initPreview() async {
    final rawPath = widget.video.file.path.trim();
    if (rawPath.isEmpty) return;

    final uri = kIsWeb ? Uri.tryParse(rawPath) : Uri.file(rawPath);
    if (uri == null || !uri.hasScheme) return;

    final controller = VideoPlayerController.networkUrl(uri);
    _controller = controller;
    try {
      await controller.initialize();
      await controller.setLooping(true);
      if (!mounted || _controller != controller) return;
      setState(() => _isInitialized = true);
    } catch (_) {
      if (!mounted || _controller != controller) return;
      setState(() => _isInitialized = false);
    }
  }

  void _disposePreview() {
    _controller?.dispose();
    _controller = null;
    _isInitialized = false;
  }

  @override
  void dispose() {
    _disposePreview();
    super.dispose();
  }

  void _togglePlayPause() {
    final c = _controller;
    if (c == null || !_isInitialized) return;
    setState(() {
      if (c.value.isPlaying) {
        c.pause();
      } else {
        c.play();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 280, minHeight: 160),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (_isInitialized && _controller != null)
              GestureDetector(
                onTap: _togglePlayPause,
                child: Container(
                  width: double.infinity,
                  color: Colors.black,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      AspectRatio(
                        aspectRatio: _controller!.value.aspectRatio > 0
                            ? _controller!.value.aspectRatio
                            : 16 / 9,
                        child: VideoPlayer(_controller!),
                      ),
                      if (!_controller!.value.isPlaying)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            PhosphorIconsFill.play,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: VideoProgressIndicator(
                          _controller!,
                          allowScrubbing: true,
                          padding: const EdgeInsets.symmetric(
                            vertical: 4,
                            horizontal: 8,
                          ),
                          colors: VideoProgressColors(
                            playedColor: ZanateColors.zanateEyeYellow,
                            bufferedColor: Colors.white38,
                            backgroundColor: Colors.white12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              Container(
                width: double.infinity,
                height: 160,
                color: widget.bgFill,
                alignment: Alignment.center,
                child: PhosphorIcon(
                  PhosphorIconsRegular.filmSlate,
                  size: 32,
                  color: widget.secondaryTextColor,
                ),
              ),
            Positioned(
              top: 8,
              right: 8,
              child: InkWell(
                onTap: widget.isSubmitting ? null : widget.onRemove,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: const BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  child: const PhosphorIcon(
                    PhosphorIconsRegular.x,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
