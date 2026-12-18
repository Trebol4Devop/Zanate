import 'package:flutter/material.dart';
import '../../../core/constants/avatar_presets.dart';
import '../../../core/services/local_storage_service.dart';
import '../../../core/services/profile_service.dart';

/// Avatar circular de usuario que respeta los índices elegidos en perfil
/// o deriva de forma determinista el avatar del autor según su hash/alias.
class UserAvatarCircle extends StatefulWidget {
  final String authorAlias;
  final String? authorHash;
  final int? avatarColorIndex;
  final int? avatarIconIndex;
  final bool isMine;
  final double size;
  final double iconSize;

  const UserAvatarCircle({
    super.key,
    required this.authorAlias,
    this.authorHash,
    this.avatarColorIndex,
    this.avatarIconIndex,
    this.isMine = false,
    this.size = 34,
    this.iconSize = 17,
  });

  @override
  State<UserAvatarCircle> createState() => _UserAvatarCircleState();
}

class _UserAvatarCircleState extends State<UserAvatarCircle> {
  int? _myColorIndex;
  int? _myIconIndex;

  @override
  void initState() {
    super.initState();
    ProfileService.profileRevision.addListener(_onProfileRevisionChanged);
    _loadMyAvatarIfNeeded();
  }

  @override
  void dispose() {
    ProfileService.profileRevision.removeListener(_onProfileRevisionChanged);
    super.dispose();
  }

  void _onProfileRevisionChanged() {
    if (widget.isMine) {
      _loadMyAvatarIfNeeded(force: true);
    }
  }

  @override
  void didUpdateWidget(covariant UserAvatarCircle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isMine && (!oldWidget.isMine || _myColorIndex == null)) {
      _loadMyAvatarIfNeeded();
    }
  }

  Future<void> _loadMyAvatarIfNeeded({bool force = false}) async {
    if (!widget.isMine) return;
    if (!force &&
        widget.avatarColorIndex != null &&
        widget.avatarIconIndex != null) {
      return;
    }
    try {
      final profile = await LocalStorageService.getUserProfile();
      if (!mounted) return;
      setState(() {
        _myColorIndex = profile.avatarColorIndex;
        _myIconIndex = profile.avatarIconIndex;
      });
    } catch (_) {
      // Fallback determinista si no hay almacenamiento local disponible en tests.
    }
  }

  @override
  Widget build(BuildContext context) {
    final trimmedAlias = widget.authorAlias.trim();
    final hasNamedAlias =
        trimmedAlias.isNotEmpty && trimmedAlias.toLowerCase() != 'anónimo';
    final seed = hasNamedAlias
        ? trimmedAlias
        : ((widget.authorHash != null && widget.authorHash!.trim().isNotEmpty)
            ? widget.authorHash!.trim()
            : widget.authorAlias);

    final int colorIdx = (widget.isMine ? _myColorIndex : null) ??
        widget.avatarColorIndex ??
        AvatarPresets.deterministicColorIndex(seed);
    final int iconIdx = (widget.isMine ? _myIconIndex : null) ??
        widget.avatarIconIndex ??
        AvatarPresets.deterministicIconIndex(seed);

    final bgColor = AvatarPresets.colorAt(colorIdx);
    final iconData = AvatarPresets.iconAt(iconIdx);

    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: bgColor,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Icon(
          iconData,
          size: widget.iconSize,
          color: Colors.white,
        ),
      ),
    );
  }
}
