import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants/zanate_colors.dart';
import '../../../core/services/local_storage_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../navigation/app_router.dart';
import '../../shared/widgets/user_avatar_circle.dart';
import '../../shared/widgets/zanate_ui.dart';
import '../sso_security_validator.dart';
import '../sso_service.dart';

class SsoAuthorizeScreen extends StatefulWidget {
  final String? clientId;
  final String? redirectUri;
  final String? state;
  final String activeAlias;
  final Function(String newAlias)? onAliasChanged;
  final SsoService? ssoService;

  const SsoAuthorizeScreen({
    super.key,
    this.clientId,
    this.redirectUri,
    this.state,
    required this.activeAlias,
    this.onAliasChanged,
    this.ssoService,
  });

  @override
  State<SsoAuthorizeScreen> createState() => _SsoAuthorizeScreenState();
}

class _SsoAuthorizeScreenState extends State<SsoAuthorizeScreen> {
  bool _isLoading = false;
  bool _isRedirecting = false;
  bool _waitingForGoogle = false;
  bool _googleAuthCompleted = false;
  bool _showPermissions = false;
  StreamSubscription<AuthState>? _googleAuthSubscription;
  String? _redirectingUrl;
  String? _authErrorMessage;
  String? _infoMessage;

  String _currentAlias = '';
  int _avatarColorIndex = 0;
  int _avatarIconIndex = 0;

  @override
  void initState() {
    super.initState();
    _currentAlias = widget.activeAlias;
    _loadUserProfile();
    if (_isAuthenticated) {
      unawaited(LocalStorageService.clearPendingSsoRequest());
    }
  }

  @override
  void dispose() {
    unawaited(_googleAuthSubscription?.cancel());
    super.dispose();
  }

  Future<void> _loadUserProfile() async {
    final profile = await LocalStorageService.getUserProfile();
    if (!mounted) return;
    setState(() {
      if (profile.alias.isNotEmpty) {
        _currentAlias = profile.alias;
      }
      _avatarColorIndex = profile.avatarColorIndex;
      _avatarIconIndex = profile.avatarIconIndex;
    });
  }

  SsoService get _ssoService => widget.ssoService ?? const SupabaseSsoService();

  SsoClientConfig? get _clientConfig =>
      SsoSecurityValidator.resolveClient(widget.clientId);

  bool get _isClientValid => _clientConfig != null;

  bool get _isRedirectUriValid {
    return SsoSecurityValidator.isValidRedirectUri(
      widget.redirectUri,
      clientId: _clientConfig?.clientId,
      allowEmptyDefault: kDebugMode,
    );
  }

  bool get _isStateValid {
    return SsoSecurityValidator.isValidState(widget.state);
  }

  bool get _isAuthenticated {
    // If backend service is configured, check authenticated user
    if (_ssoService.isConfigured) {
      return _ssoService.isAuthenticated;
    }
    // If running in offline / dev mode without live backend, allow local test session
    return true;
  }

  void _handleGoogleAuthState(AuthState state) {
    if (_googleAuthCompleted ||
        state.event != AuthChangeEvent.signedIn ||
        state.session?.user.isAnonymous != false) {
      return;
    }

    _googleAuthCompleted = true;
    unawaited(_googleAuthSubscription?.cancel());
    _googleAuthSubscription = null;
    if (!mounted) return;

    setState(() {
      _isLoading = false;
      _waitingForGoogle = false;
    });
    unawaited(LocalStorageService.clearPendingSsoRequest());
    _loadUserProfile();
  }

  Future<void> _handleGoogleSignIn() async {
    setState(() {
      _isLoading = true;
      _waitingForGoogle = false;
      _googleAuthCompleted = false;
      _authErrorMessage = null;
      _infoMessage = null;
    });

    await _googleAuthSubscription?.cancel();
    _googleAuthSubscription = SupabaseService.client.auth.onAuthStateChange
        .listen(_handleGoogleAuthState);

    try {
      if (_isClientValid && _isRedirectUriValid && _isStateValid) {
        await LocalStorageService.savePendingSsoRequest(
          clientId: _clientConfig!.clientId,
          redirectUri: widget.redirectUri?.trim(),
          state: widget.state!.trim(),
        );
      }
      final currentUrl = SupabaseService.oauthRedirectUrl;
      final launched = await SupabaseService.signInWithGoogle(
        redirectTo: currentUrl,
      );
      if (!launched) {
        throw StateError('No se pudo iniciar el acceso con Google.');
      }
      if (mounted && !_googleAuthCompleted) {
        setState(() {
          _isLoading = false;
          _waitingForGoogle = true;
        });
      }
    } catch (e) {
      await _googleAuthSubscription?.cancel();
      _googleAuthSubscription = null;
      if (mounted) {
        setState(() {
          _isLoading = false;
          _waitingForGoogle = false;
          _authErrorMessage = 'Error al conectar con Google.';
        });
      }
    }
  }

  String get _effectiveRedirectUri {
    final fallback =
        _clientConfig?.defaultLocalRedirectUri ??
        SsoSecurityValidator.defaultLocalRedirectUri;
    final raw = widget.redirectUri?.trim();
    if (raw == null || raw.isEmpty) {
      return fallback;
    }

    // Si estamos en entorno web local (localhost) y el redirect_uri enviado apunta a producción,
    // garantizamos redirigir al cliente local.
    final isLocalWeb =
        kIsWeb &&
        (Uri.base.host == 'localhost' || Uri.base.host == '127.0.0.1');
    if (isLocalWeb &&
        (raw.contains('netlify.app') || raw.contains('pemtree.'))) {
      return fallback;
    }

    return raw;
  }

  Future<void> _handleAuthorize() async {
    setState(() {
      _isLoading = true;
    });
    unawaited(LocalStorageService.clearPendingSsoRequest());

    String accessToken = '';
    String refreshToken = '';
    int? expiresIn;

    if (_ssoService.isConfigured) {
      try {
        final session = await _ssoService.getCurrentSession();
        if (session != null) {
          accessToken = session.accessToken;
          refreshToken = session.refreshToken;
          expiresIn = session.expiresIn;
        }
      } catch (e) {
        debugPrint('[SsoAuthorizeScreen] Error obteniendo sesión: ${e.runtimeType}');
      }
    }

    // Fallback for local mock testing
    if (accessToken.isEmpty) {
      if (_ssoService.isConfigured) {
        setState(() {
          _isLoading = false;
          _authErrorMessage =
              'Tu sesión no está activa. Inicia sesión de nuevo para autorizar el acceso.';
        });
        return;
      }

      // Sin servicio de backend configurado solo se permite el mock en depuración local.
      if (!kDebugMode) {
        setState(() {
          _isLoading = false;
          _authErrorMessage =
              'El servicio de autenticación no está configurado en esta compilación.';
        });
        return;
      }

      final timestamp = DateTime.now().millisecondsSinceEpoch;
      accessToken = 'mock_sso_access_token_$timestamp';
      refreshToken = 'mock_sso_refresh_token_$timestamp';
      expiresIn = 3600;
    }

    final targetUrl = SsoSecurityValidator.buildSuccessRedirectUrl(
      redirectUri: _effectiveRedirectUri,
      accessToken: accessToken,
      refreshToken: refreshToken,
      state: widget.state,
      expiresIn: expiresIn,
    );

    setState(() {
      _isLoading = false;
      _isRedirecting = true;
      _redirectingUrl = targetUrl;
    });

    await _performRedirect(targetUrl);
  }

  Future<void> _handleCancel() async {
    setState(() {
      _isLoading = true;
    });
    unawaited(LocalStorageService.clearPendingSsoRequest());

    final targetUrl = SsoSecurityValidator.buildCancelRedirectUrl(
      redirectUri: _effectiveRedirectUri,
      state: widget.state,
      error: 'access_denied',
      errorDescription: 'El usuario canceló la autorización',
    );

    setState(() {
      _isLoading = false;
      _isRedirecting = true;
      _redirectingUrl = targetUrl;
    });

    await _performRedirect(targetUrl);
  }

  Future<void> _performRedirect(String url) async {
    try {
      final uri = Uri.parse(url);
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.platformDefault,
        webOnlyWindowName: '_self',
      );
      if (!launched) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      debugPrint('Error al redirigir a PEMTREE: ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: ZanateColors.bg(isDark),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: _buildBody(theme, isDark),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(ThemeData theme, bool isDark) {
    if (!_isClientValid) {
      return _buildSecurityErrorCard(
        theme: theme,
        isDark: isDark,
        title: 'Aplicación no reconocida',
        description:
            'Esta aplicación no tiene permiso para conectarse con Zanate.',
      );
    }

    if (!_isRedirectUriValid) {
      return _buildSecurityErrorCard(
        theme: theme,
        isDark: isDark,
        title: 'Enlace no autorizado',
        description:
            'La dirección de retorno no está autorizada para esta aplicación.',
      );
    }

    if (!_isStateValid) {
      return _buildSecurityErrorCard(
        theme: theme,
        isDark: isDark,
        title: 'Solicitud incompleta',
        description:
            'Falta información necesaria para validar esta conexión.',
      );
    }

    if (_isRedirecting) {
      return _buildRedirectingCard(theme, isDark);
    }

    if (!_isAuthenticated) {
      return _buildLoginCard(theme, isDark);
    }

    return _buildConsentCard(theme, isDark);
  }

  Widget _buildSecurityErrorCard({
    required ThemeData theme,
    required bool isDark,
    required String title,
    required String description,
  }) {
    final textSecondary = ZanateColors.textSecondary(isDark);

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: ZanateColors.card(isDark),
        borderRadius: BorderRadius.circular(20),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.red.shade900.withValues(alpha: 0.25)
                  : Colors.red.shade50,
              shape: BoxShape.circle,
            ),
            child: Icon(
              PhosphorIconsFill.shieldWarning,
              size: 36,
              color: isDark ? Colors.red.shade300 : Colors.red.shade700,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w800,
              fontSize: 19,
              color: isDark ? Colors.red.shade300 : Colors.red.shade700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            description,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.4,
              color: textSecondary,
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: ZanateColors.ctaBg(isDark),
              foregroundColor: ZanateColors.ctaFg(isDark),
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(PhosphorIconsRegular.house, size: 18),
            label: const Text(
              'Ir a Zanate',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            onPressed: () {
              final router = GoRouter.maybeOf(context);
              if (router != null) {
                router.go(AppRoutes.foro);
              } else {
                Navigator.of(
                  context,
                ).pushNamedAndRemoveUntil('/', (_) => false);
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildConsentCard(ThemeData theme, bool isDark) {
    final client = _clientConfig!;
    final userEmail = _ssoService.currentUserEmail ??
        SupabaseService.currentUser?.email ??
        'usuario@estudiante.usac.edu.gt';
    final userAlias = _currentAlias.isNotEmpty
        ? _currentAlias
        : 'Estudiante USAC';
    final textPrimary = ZanateColors.textPrimary(isDark);
    final textSecondary = ZanateColors.textSecondary(isDark);
    final textMuted = ZanateColors.textMuted(isDark);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: ZanateColors.card(isDark),
        borderRadius: BorderRadius.circular(20),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildConnectedLogosRow(client, isDark),
          const SizedBox(height: 14),
          Text(
            'Conectar con ${client.displayName}',
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w800,
              fontSize: 20,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            client.description,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.4,
              color: textSecondary,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ZanateColors.surface(isDark),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                UserAvatarCircle(
                  authorAlias: userAlias,
                  avatarColorIndex: _avatarColorIndex,
                  avatarIconIndex: _avatarIconIndex,
                  isMine: true,
                  size: 38,
                  iconSize: 19,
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
                              userAlias,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            PhosphorIconsFill.sealCheck,
                            size: 15,
                            color: isDark
                                ? ZanateColors.zanateEyeYellow
                                : ZanateColors.zanateBlack,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        userEmail,
                        style: TextStyle(fontSize: 12, color: textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              color: ZanateColors.surface(isDark),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() {
                    _showPermissions = !_showPermissions;
                  }),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Ver permisos',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: textPrimary,
                            ),
                          ),
                        ),
                        Icon(
                          _showPermissions
                              ? PhosphorIconsRegular.caretUp
                              : PhosphorIconsRegular.caretDown,
                          size: 16,
                          color: textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_showPermissions)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (int i = 0; i < client.permissions.length; i++) ...[
                          if (i > 0) const SizedBox(height: 6),
                          _buildPermissionRow(
                            i == 0
                                ? PhosphorIconsRegular.userCircle
                                : i == 1
                                    ? PhosphorIconsRegular.chatTeardropText
                                    : PhosphorIconsRegular.lockSimple,
                            client.permissions[i],
                            isDark: isDark,
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ZanateColors.surface(isDark),
                    foregroundColor: textPrimary,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _isLoading ? null : _handleCancel,
                  child: const Text(
                    'Cancelar',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ZanateColors.ctaBg(isDark),
                    foregroundColor: ZanateColors.ctaFg(isDark),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _isLoading ? null : _handleAuthorize,
                  child: _isLoading
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: ZanateColors.ctaFg(isDark),
                          ),
                        )
                      : const Text(
                          'Autorizar',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionRow(
    IconData icon,
    String text, {
    required bool isDark,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 16,
          color: isDark
              ? ZanateColors.zanateEyeYellow
              : ZanateColors.zanateBlack,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              height: 1.35,
              color: ZanateColors.textSecondary(isDark),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildConnectedLogosRow(SsoClientConfig client, bool isDark) {
    final textPrimary = ZanateColors.textPrimary(isDark);
    final textMuted = ZanateColors.textMuted(isDark);
    final logoBoxDecoration = BoxDecoration(
      color: ZanateColors.surface(isDark),
      borderRadius: BorderRadius.circular(14),
    );

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 48,
          height: 48,
          padding: const EdgeInsets.all(7),
          decoration: logoBoxDecoration,
          child: Image.asset(
            'assets/images/zanate_logo.png',
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => Icon(
              PhosphorIconsBold.bird,
              color: textPrimary,
              size: 22,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Icon(
          PhosphorIconsRegular.arrowsLeftRight,
          size: 18,
          color: textMuted,
        ),
        const SizedBox(width: 12),
        Container(
          width: 48,
          height: 48,
          padding: const EdgeInsets.all(7),
          decoration: logoBoxDecoration,
          child: client.logoAssetPath != null
              ? Image.asset(
                  client.logoAssetPath!,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => Icon(
                    PhosphorIconsRegular.appWindow,
                    color: textPrimary,
                    size: 22,
                  ),
                )
              : Icon(
                  PhosphorIconsRegular.appWindow,
                  color: textPrimary,
                  size: 22,
                ),
        ),
      ],
    );
  }

  Widget _buildLoginCard(ThemeData theme, bool isDark) {
    final client = _clientConfig!;
    final textPrimary = ZanateColors.textPrimary(isDark);
    final textSecondary = ZanateColors.textSecondary(isDark);

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: ZanateColors.card(isDark),
        borderRadius: BorderRadius.circular(20),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildConnectedLogosRow(client, isDark),
          const SizedBox(height: 14),
          Text(
            'Inicia sesión para continuar',
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w800,
              fontSize: 20,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Conecta tu cuenta con ${client.displayName}.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: textSecondary,
            ),
          ),
          const SizedBox(height: 20),

          if (_authErrorMessage != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF7F1D1D).withValues(alpha: 0.35)
                    : const Color(0xFFFEE2E2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _authErrorMessage!,
                style: TextStyle(
                  color: isDark
                      ? const Color(0xFFFCA5A5)
                      : const Color(0xFFB91C1C),
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],

          if (_infoMessage != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: ZanateColors.zanateEyeYellow.withValues(
                  alpha: isDark ? 0.16 : 0.18,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _infoMessage!,
                style: TextStyle(
                  color: textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],

          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  isDark ? ZanateColors.surface(isDark) : Colors.white,
              foregroundColor: textPrimary,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: _isLoading
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: textPrimary,
                    ),
                  )
                : const ZanateGoogleIcon(size: 20),
            label: Text(
              _isLoading ? 'Conectando...' : 'Continuar con Google',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            onPressed: (_isLoading || _waitingForGoogle)
                ? null
                : _handleGoogleSignIn,
          ),
          if (_waitingForGoogle) ...[
            const SizedBox(height: 10),
            Text(
              'Completa el acceso en Google y regresa aquí.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: textSecondary),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRedirectingCard(ThemeData theme, bool isDark) {
    final client = _clientConfig;
    final clientName = client?.displayName ?? 'la aplicación';
    final textPrimary = ZanateColors.textPrimary(isDark);

    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: ZanateColors.card(isDark),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 44,
            height: 44,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: ZanateColors.focusBorder(isDark),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Redirigiendo a $clientName...',
            textAlign: TextAlign.center,
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w700,
              fontSize: 18,
              color: textPrimary,
            ),
          ),
          if (_redirectingUrl != null) ...[
            const SizedBox(height: 16),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: isDark
                    ? ZanateColors.zanateEyeYellow
                    : ZanateColors.zanateBlack,
              ),
              onPressed: () => _performRedirect(_redirectingUrl!),
              child: const Text('Abrir manualmente'),
            ),
          ],
        ],
      ),
    );
  }
}
