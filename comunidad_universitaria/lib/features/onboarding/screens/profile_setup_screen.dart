import 'dart:math';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/constants/anonymous_aliases.dart';
import '../../../core/constants/avatar_presets.dart';
import '../../../core/constants/zanate_colors.dart';
import '../../../core/services/profile_service.dart';
import '../../shared/widgets/user_avatar_circle.dart';

enum _SetupStep { alias, avatar }

/// Flujo inicial de 2 pasos (Alias -> Avatar) para configurar una sola vez
/// la identidad persistente del usuario. Ambos pasos son omitibles:
/// solo al omitir se genera un valor aleatorio y se guarda de forma permanente.
class ProfileSetupScreen extends StatefulWidget {
  final ProfileSetupStatus initialStatus;
  final void Function(String? alias, int? colorIndex, int? iconIndex)
      onCompleted;
  final Future<String> Function(String rawAlias)? saveAliasFn;
  final Future<void> Function(int colorIndex, int iconIndex)? saveAvatarFn;
  final String Function()? generateAliasFn;
  final Random? random;

  const ProfileSetupScreen({
    super.key,
    required this.initialStatus,
    required this.onCompleted,
    this.saveAliasFn,
    this.saveAvatarFn,
    this.generateAliasFn,
    this.random,
  });

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  late final List<_SetupStep> _steps;
  int _stepIndex = 0;

  late final TextEditingController _aliasController;
  late String? _savedAlias;
  late int _selectedColor;
  late int _selectedIcon;
  int? _savedColor;
  int? _savedIcon;

  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _steps = [
      if (widget.initialStatus.needsAlias) _SetupStep.alias,
      if (widget.initialStatus.needsAvatar) _SetupStep.avatar,
    ];
    if (_steps.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.onCompleted(
            widget.initialStatus.alias,
            widget.initialStatus.avatarColorIndex,
            widget.initialStatus.avatarIconIndex,
          );
        }
      });
    }

    _savedAlias = widget.initialStatus.alias;
    _aliasController = TextEditingController(text: '');
    _savedColor = widget.initialStatus.avatarColorIndex;
    _savedIcon = widget.initialStatus.avatarIconIndex;
    _selectedColor = widget.initialStatus.avatarColorIndex ?? 0;
    _selectedIcon = widget.initialStatus.avatarIconIndex ?? 0;
  }

  @override
  void dispose() {
    _aliasController.dispose();
    super.dispose();
  }

  Random get _rng => widget.random ?? Random();

  String _generateRandomAlias() =>
      widget.generateAliasFn?.call() ?? AnonymousAliasGenerator.generate(_rng);

  Future<String> _persistAlias(String alias) async {
    if (widget.saveAliasFn != null) {
      return widget.saveAliasFn!(alias);
    }
    return ProfileService.saveAccountAlias(alias);
  }

  Future<void> _persistAvatar(int colorIndex, int iconIndex) async {
    if (widget.saveAvatarFn != null) {
      await widget.saveAvatarFn!(colorIndex, iconIndex);
      return;
    }
    await ProfileService.saveProfileAvatar(
      colorIndex: colorIndex,
      iconIndex: iconIndex,
    );
  }

  void _advanceOrFinish() {
    if (!mounted) return;
    if (_stepIndex + 1 < _steps.length) {
      setState(() {
        _stepIndex++;
        _errorMessage = null;
        _isSaving = false;
      });
      return;
    }
    setState(() {
      _errorMessage = null;
      _isSaving = false;
    });
    widget.onCompleted(_savedAlias, _savedColor, _savedIcon);
  }

  Future<void> _submitAlias() async {
    final normalized =
        AnonymousAliasGenerator.normalizeCustomAlias(_aliasController.text);
    if (!AnonymousAliasGenerator.isValidCustomAlias(normalized)) {
      setState(() {
        _errorMessage = 'El alias debe tener entre 2 y 32 caracteres.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final claimed = await _persistAlias(normalized);
      if (!mounted) return;
      _savedAlias = claimed;
      _advanceOrFinish();
    } on AliasException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = 'No se pudo guardar el alias. Intenta de nuevo.';
      });
    }
  }

  Future<void> _skipAlias() async {
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      String? claimed;
      for (int attempt = 0; attempt < 3; attempt++) {
        final candidate = attempt == 0
            ? _generateRandomAlias()
            : '${_generateRandomAlias()} ${10 + _rng.nextInt(89)}';
        try {
          claimed = await _persistAlias(candidate);
          break;
        } on AliasException catch (e) {
          if (e.code != 'alias_taken' || attempt == 2) rethrow;
        }
      }
      if (!mounted) return;
      _savedAlias = claimed;
      _advanceOrFinish();
    } on AliasException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = 'No se pudo asignar un alias. Intenta de nuevo.';
      });
    }
  }

  Future<void> _submitAvatar() async {
    await _saveAvatarChoice(_selectedColor, _selectedIcon);
  }

  Future<void> _skipAvatar() async {
    final rng = _rng;
    final colorIdx = rng.nextInt(AvatarPresets.colors.length);
    final iconIdx = rng.nextInt(AvatarPresets.icons.length);
    setState(() {
      _selectedColor = colorIdx;
      _selectedIcon = iconIdx;
    });
    await _saveAvatarChoice(colorIdx, iconIdx);
  }

  Future<void> _saveAvatarChoice(int colorIdx, int iconIdx) async {
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      await _persistAvatar(colorIdx, iconIdx);
      if (!mounted) return;
      _savedColor = colorIdx;
      _savedIcon = iconIdx;
      _advanceOrFinish();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = 'No se pudo guardar el avatar. Intenta de nuevo.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_steps.isEmpty) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = ZanateColors.bg(isDark);
    final surfaceColor = ZanateColors.surface(isDark);
    final titleColor = ZanateColors.textPrimary(isDark);
    final subtleColor = ZanateColors.textSecondary(isDark);
    final currentStep = _steps[_stepIndex];

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: bgColor,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_steps.length > 1) ...[
                      Row(
                        children: List.generate(_steps.length, (i) {
                          final active = i <= _stepIndex;
                          return Expanded(
                            child: Container(
                              height: 4,
                              margin: EdgeInsets.only(
                                right: i == _steps.length - 1 ? 0 : 8,
                              ),
                              decoration: BoxDecoration(
                                color: active
                                    ? ZanateColors.zanateEyeYellow
                                    : surfaceColor,
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 24),
                    ],
                    if (currentStep == _SetupStep.alias)
                      _buildAliasStep(isDark, titleColor, subtleColor, surfaceColor)
                    else
                      _buildAvatarStep(isDark, titleColor, subtleColor, surfaceColor),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAliasStep(
    bool isDark,
    Color titleColor,
    Color subtleColor,
    Color surfaceColor,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Elige tu alias',
          style: GoogleFonts.outfit(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: titleColor,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Así te verán en el foro y en los grupos.',
          style: TextStyle(fontSize: 13.5, color: subtleColor),
        ),
        const SizedBox(height: 22),
        TextField(
          controller: _aliasController,
          enabled: !_isSaving,
          maxLength: AnonymousAliasGenerator.maxAliasLength,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _isSaving ? null : _submitAlias(),
          onChanged: (_) {
            if (_errorMessage != null) {
              setState(() => _errorMessage = null);
            }
          },
          style: TextStyle(
            color: titleColor,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
          decoration: InputDecoration(
            hintText: 'Tu alias',
            counterText: '',
            filled: true,
            fillColor: surfaceColor,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
            suffixIcon: IconButton(
              tooltip: 'Sugerir alias',
              onPressed: _isSaving
                  ? null
                  : () {
                      setState(() {
                        _aliasController.text = _generateRandomAlias();
                        _errorMessage = null;
                      });
                    },
              icon: Icon(
                PhosphorIconsRegular.diceFive,
                color: subtleColor,
                size: 20,
              ),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: titleColor, width: 1.5),
            ),
          ),
        ),
        if (_errorMessage != null) ...[
          const SizedBox(height: 10),
          Text(
            _errorMessage!,
            style: const TextStyle(color: Color(0xFFEF4444), fontSize: 12.5),
          ),
        ],
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: _isSaving ? null : _submitAlias,
          style: ElevatedButton.styleFrom(
            backgroundColor: ZanateColors.ctaBg(isDark),
            foregroundColor: ZanateColors.ctaFg(isDark),
            elevation: 0,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: _isSaving
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: ZanateColors.ctaFg(isDark),
                  ),
                )
              : const Text(
                  'Continuar',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                ),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _isSaving ? null : _skipAlias,
          style: TextButton.styleFrom(
            foregroundColor: subtleColor,
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
          child: const Text(
            'Omitir',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _buildAvatarStep(
    bool isDark,
    Color titleColor,
    Color subtleColor,
    Color surfaceColor,
  ) {
    final previewAlias = _savedAlias ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Elige tu avatar',
          style: GoogleFonts.outfit(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: titleColor,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Selecciona un color y un ícono.',
          style: TextStyle(fontSize: 13.5, color: subtleColor),
        ),
        const SizedBox(height: 22),
        Center(
          child: UserAvatarCircle(
            authorAlias: previewAlias,
            avatarColorIndex: _selectedColor,
            avatarIconIndex: _selectedIcon,
            size: 84,
            iconSize: 40,
          ),
        ),
        const SizedBox(height: 22),
        Text(
          'Color',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: subtleColor,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: List.generate(AvatarPresets.colors.length, (index) {
            final selected = index == _selectedColor;
            return InkWell(
              onTap: _isSaving
                  ? null
                  : () => setState(() => _selectedColor = index),
              borderRadius: BorderRadius.circular(99),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AvatarPresets.colors[index],
                  shape: BoxShape.circle,
                  border: selected
                      ? Border.all(color: titleColor, width: 2.5)
                      : null,
                ),
                child: selected
                    ? const Icon(
                        PhosphorIconsBold.check,
                        size: 16,
                        color: Colors.white,
                      )
                    : null,
              ),
            );
          }),
        ),
        const SizedBox(height: 20),
        Text(
          'Ícono',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: subtleColor,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: List.generate(AvatarPresets.icons.length, (index) {
            final selected = index == _selectedIcon;
            return InkWell(
              onTap: _isSaving
                  ? null
                  : () => setState(() => _selectedIcon = index),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: selected
                      ? AvatarPresets.colorAt(_selectedColor)
                      : surfaceColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  AvatarPresets.icons[index],
                  size: 20,
                  color: selected ? Colors.white : titleColor,
                ),
              ),
            );
          }),
        ),
        if (_errorMessage != null) ...[
          const SizedBox(height: 12),
          Text(
            _errorMessage!,
            style: const TextStyle(color: Color(0xFFEF4444), fontSize: 12.5),
          ),
        ],
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: _isSaving ? null : _submitAvatar,
          style: ElevatedButton.styleFrom(
            backgroundColor: ZanateColors.ctaBg(isDark),
            foregroundColor: ZanateColors.ctaFg(isDark),
            elevation: 0,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: _isSaving
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: ZanateColors.ctaFg(isDark),
                  ),
                )
              : const Text(
                  'Guardar',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                ),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _isSaving ? null : _skipAvatar,
          style: TextButton.styleFrom(
            foregroundColor: subtleColor,
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
          child: const Text(
            'Omitir',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
