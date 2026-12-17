import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../shared/widgets/zanate_images.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/zanate_colors.dart';
import '../../../core/services/local_storage_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/responsive.dart';
import '../../shared/widgets/zanate_ui.dart';
import '../../verification/screens/verification_flow_screen.dart';
import '../../verification/state/verification_controller.dart';
import '../../verification/utils/verification_validators.dart';
import '../../verification/widgets/verification_gate.dart';
import '../state/session_controller.dart';
import '../widgets/auth_gate.dart';
import 'no_institutional_email_screen.dart';

/// Destino posterior a un inicio de sesión exitoso.
enum AuthPostLoginDestination {
  caminoA,
  noInstitutional,
  alreadyVerified,
}

/// Pantalla / modal de acceso inicial donde se ofrece el inicio de sesión con Google
/// y el acceso alternativo para usuarios sin correo institucional.
class AuthGatewayScreen extends StatefulWidget {
  final VerificationController? verificationController;
  final SessionController? sessionController;
  final AuthApi? authApi;
  final bool isModal;
  final String? title;
  final String? subtitle;
  final VoidCallback? onAuthenticatedSuccess;

  const AuthGatewayScreen({
    super.key,
    this.verificationController,
    this.sessionController,
    this.authApi,
    this.isModal = false,
    this.title,
    this.subtitle,
    this.onAuthenticatedSuccess,
  });

  /// Evalúa a qué pantalla o paso debe dirigirse el usuario tras iniciar sesión.
  static AuthPostLoginDestination determinePostLoginDestination({
    required String? email,
    required bool isUnverified,
  }) {
    final cleanEmail = (email ?? '').trim();
    final isInst = VerificationValidators.isInstitutionalEmail(cleanEmail);
    if (isInst) {
      if (isUnverified) {
        return AuthPostLoginDestination.caminoA;
      } else {
        return AuthPostLoginDestination.alreadyVerified;
      }
    } else {
      return AuthPostLoginDestination.noInstitutional;
    }
  }

  /// Muestra el gateway de autenticación de forma modal o como pantalla.
  static Future<bool> show(
    BuildContext context, {
    VerificationController? verificationController,
    SessionController? sessionController,
    AuthApi? authApi,
    String? title,
    String? subtitle,
    bool modal = true,
  }) async {
    if (modal) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final modalBg = ZanateColors.card(isDark);
      if (Responsive.isMobile(context)) {
        final res = await showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          backgroundColor: modalBg,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            side: BorderSide.none,
          ),
          builder: (ctx) => AuthGatewayScreen(
            verificationController: verificationController,
            sessionController: sessionController,
            authApi: authApi,
            title: title,
            subtitle: subtitle,
            isModal: true,
          ),
        );
        return res ?? false;
      } else {
        final res = await showDialog<bool>(
          context: context,
          builder: (ctx) => Dialog(
            backgroundColor: modalBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide.none,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: AuthGatewayScreen(
                verificationController: verificationController,
                sessionController: sessionController,
                authApi: authApi,
                title: title,
                subtitle: subtitle,
                isModal: true,
              ),
            ),
          ),
        );
        return res ?? false;
      }
    } else {
      final res = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => AuthGatewayScreen(
            verificationController: verificationController,
            sessionController: sessionController,
            authApi: authApi,
            title: title,
            subtitle: subtitle,
            isModal: false,
          ),
        ),
      );
      return res ?? false;
    }
  }

  @override
  State<AuthGatewayScreen> createState() => _AuthGatewayScreenState();
}

class _AuthGatewayScreenState extends State<AuthGatewayScreen>
    with WidgetsBindingObserver {
  bool _isLoading = false;
  bool _waitingForGoogle = false;
  String? _errorMessage;
  StreamSubscription<AuthState>? _authSubscription;
  Timer? _resumeGraceTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _resumeGraceTimer?.cancel();
    unawaited(_authSubscription?.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _waitingForGoogle) {
      _resumeGraceTimer?.cancel();
      _resumeGraceTimer = Timer(
        const Duration(milliseconds: 1500),
        _verifyAuthAfterResume,
      );
    }
  }

  void _verifyAuthAfterResume() {
    if (!mounted || !_waitingForGoogle) return;
    final api = widget.authApi;
    final currentUser = api != null
        ? api.currentUser
        : (SupabaseConfig.isConfigured
            ? SupabaseService.client.auth.currentUser
            : null);

    if (currentUser != null && !currentUser.isAnonymous) {
      _resumeGraceTimer?.cancel();
      unawaited(_authSubscription?.cancel());
      _authSubscription = null;
      setState(() {
        _isLoading = false;
        _waitingForGoogle = false;
      });
      if (AuthGate.hasActiveInstance) {
        widget.onAuthenticatedSuccess?.call();
        Navigator.of(context).pop(true);
        return;
      }
      _handlePostLogin(currentUser);
      return;
    }

    _cancelPendingGoogleWait();
  }

  void _cancelPendingGoogleWait() {
    _resumeGraceTimer?.cancel();
    unawaited(_authSubscription?.cancel());
    _authSubscription = null;
    unawaited(LocalStorageService.clearPendingAuthIntent());
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _waitingForGoogle = false;
    });
  }

  Future<void> _handlePostLogin(User user) async {
    final ctrl = widget.verificationController ??
        VerificationGate.maybeOf(context);
    // Asegura el estado real antes de decidir el destino (verificación automática vs. ya
    // verificado). Sin esto, un perfil ya verificado podría entrar a la verificación automática.
    if (ctrl != null) {
      await ctrl.loadStatus();
    }
    final isUnverified = ctrl?.isUnverified ?? true;
    final destination = AuthGatewayScreen.determinePostLoginDestination(
      email: user.email,
      isUnverified: isUnverified,
    );

    if (!mounted) return;

    switch (destination) {
      case AuthPostLoginDestination.caminoA:
        final effectiveCtrl = ctrl ?? VerificationController();
        await VerificationFlowScreen.show(
          context,
          controller: effectiveCtrl,
          initialTab: 0,
        );
        if (mounted) {
          widget.onAuthenticatedSuccess?.call();
          Navigator.of(context).pop(true);
        }
        break;

      case AuthPostLoginDestination.noInstitutional:
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => NoInstitutionalEmailScreen(
              verificationController: ctrl,
              sessionController: widget.sessionController,
              authApi: widget.authApi,
            ),
          ),
        );
        if (mounted) {
          widget.onAuthenticatedSuccess?.call();
          Navigator.of(context).pop(true);
        }
        break;

      case AuthPostLoginDestination.alreadyVerified:
        widget.onAuthenticatedSuccess?.call();
        Navigator.of(context).pop(true);
        break;
    }
  }

  Future<void> _handleGoogleSignIn() async {
    final sCtrl =
        widget.sessionController ?? SessionController.maybeOf(context);
    setState(() {
      _isLoading = true;
      _waitingForGoogle = false;
      _errorMessage = null;
    });

    _authSubscription?.cancel();
    final api = widget.authApi;
    final stream = api != null
        ? api.onAuthStateChange
        : (SupabaseConfig.isConfigured
            ? SupabaseService.client.auth.onAuthStateChange
            : const Stream<AuthState>.empty());

    _authSubscription = stream.listen((state) {
      final user = state.session?.user;
      if (state.event == AuthChangeEvent.signedIn &&
          user != null &&
          !user.isAnonymous) {
        _resumeGraceTimer?.cancel();
        unawaited(_authSubscription?.cancel());
        _authSubscription = null;
        if (mounted) {
          setState(() {
            _isLoading = false;
            _waitingForGoogle = false;
          });
          if (AuthGate.hasActiveInstance) {
            widget.onAuthenticatedSuccess?.call();
            Navigator.of(context).pop(true);
            return;
          }
          _handlePostLogin(user);
        }
      }
    });

    try {
      await LocalStorageService.setPendingAuthIntent('auto');
      final redirectUrl = SupabaseService.oauthRedirectUrl;
      bool launched = false;
      if (widget.authApi != null) {
        launched =
            await widget.authApi!.signInWithGoogle(redirectTo: redirectUrl);
      } else if (sCtrl != null) {
        launched = await sCtrl.signInWithGoogle(redirectTo: redirectUrl);
      } else {
        launched =
            await SupabaseService.signInWithGoogle(redirectTo: redirectUrl);
      }

      if (!launched) {
        throw StateError('No se pudo iniciar el acceso con Google.');
      }

      final currentUser =
          widget.authApi?.currentUser ?? SupabaseService.currentUser;
      if (currentUser != null && !currentUser.isAnonymous) {
        unawaited(_authSubscription?.cancel());
        _authSubscription = null;
        if (mounted) {
          setState(() {
            _isLoading = false;
            _waitingForGoogle = false;
          });
          _handlePostLogin(currentUser);
        }
        return;
      }

      if (mounted) {
        setState(() {
          _isLoading = false;
          _waitingForGoogle = true;
        });
      }
    } catch (e) {
      _authSubscription?.cancel();
      _authSubscription = null;
      if (mounted) {
        setState(() {
          _isLoading = false;
          _waitingForGoogle = false;
          _errorMessage =
              'No se pudo iniciar sesión con Google. Inténtalo de nuevo.';
        });
      }
    }
  }

  void _handleOpenNoInstitutional() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => NoInstitutionalEmailScreen(
          verificationController: widget.verificationController,
          sessionController: widget.sessionController,
          authApi: widget.authApi,
        ),
      ),
    );
  }

  Widget _buildAuthContent(
    BuildContext context, {
    required bool isDark,
    bool showLogoBadge = true,
    double? logoSize,
    bool isCompact = false,
  }) {
    final theme = Theme.of(context);
    final accentColor = ZanateColors.textPrimary(isDark);
    final subtleText = ZanateColors.textSecondary(isDark);
    final buttonBgColor = ZanateColors.surface(isDark);
    final isBusy = _isLoading || _waitingForGoogle;
    final resolvedLogoSize = logoSize ?? (widget.isModal ? 80.0 : 104.0);
    final resolvedBrandSize = widget.isModal ? 28.0 : (isCompact ? 34.0 : 40.0);

    final titleText = widget.title ?? 'Inicio de sesión';
    final subtitleText = (widget.subtitle ?? '').trim();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showLogoBadge) ...[
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: resolvedLogoSize,
                  height: resolvedLogoSize,
                  child: Image.asset(
                    'assets/images/zanate_logo.png',
                    fit: BoxFit.contain,
                    cacheWidth: resolveImageCacheExtent(
                      context,
                      resolvedLogoSize,
                      maxPhysicalExtent: 800,
                    ),
                    errorBuilder: (context, error, stackTrace) => Icon(
                      PhosphorIconsRegular.bird,
                      color: accentColor,
                      size: resolvedLogoSize * 0.6,
                    ),
                  ),
                ),
                SizedBox(height: widget.isModal ? 8 : (isCompact ? 6 : 10)),
                Text(
                  'Zanate',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.croissantOne(
                    fontSize: resolvedBrandSize,
                    fontWeight: FontWeight.w700,
                    letterSpacing: widget.isModal ? 0 : 0.5,
                    color: accentColor,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: widget.isModal ? 24 : (isCompact ? 28 : 40)),
        ],
        Text(
          titleText,
          textAlign: showLogoBadge ? TextAlign.center : TextAlign.start,
          style: GoogleFonts.outfit(
            fontSize: widget.isModal ? 19 : 22,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            height: 1.15,
            color: accentColor,
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: showLogoBadge ? Alignment.center : Alignment.centerLeft,
          child: const ZanateAccentBar(),
        ),
        if (subtitleText.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            subtitleText,
            textAlign: showLogoBadge ? TextAlign.center : TextAlign.start,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: 12.5,
              height: 1.35,
              color: subtleText,
            ),
          ),
        ],
        const SizedBox(height: 20),

        // Manejo de errores con reintento
        if (_errorMessage != null) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF3F1616)
                  : const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF991B1B)
                    : const Color(0xFFFCA5A5),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      PhosphorIconsRegular.warningCircle,
                      color: isDark
                          ? const Color(0xFFF87171)
                          : const Color(0xFFEF4444),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: TextStyle(
                          color: isDark
                              ? const Color(0xFFFCA5A5)
                              : const Color(0xFF991B1B),
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: isDark
                          ? const Color(0xFFF87171)
                          : const Color(0xFFEF4444),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                    ),
                    icon: const Icon(PhosphorIconsRegular.arrowClockwise, size: 16),
                    label: const Text(
                      'Reintentar',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    onPressed: isBusy ? null : _handleGoogleSignIn,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Botón Continuar con Google
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: accentColor,
            backgroundColor: buttonBgColor,
            side: BorderSide.none,
            minimumSize: const Size.fromHeight(54),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          icon: _isLoading
              ? SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: accentColor,
                  ),
                )
              : const ZanateGoogleIcon(size: 20),
          label: Text(
            _isLoading ? 'Conectando...' : 'Continuar con Google',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
          onPressed: isBusy ? null : _handleGoogleSignIn,
        ),

        if (_waitingForGoogle) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: ZanateColors.zanateEyeYellow
                  .withValues(alpha: isDark ? 0.16 : 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  PhosphorIconsFill.info,
                  size: 18,
                  color: isDark
                      ? ZanateColors.zanateEyeYellow
                      : const Color(0xFFB45309),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Completa el acceso en Google',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: isDark
                          ? const Color(0xFFFDE68A)
                          : const Color(0xFF334155),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: _cancelPendingGoogleWait,
                  style: TextButton.styleFrom(
                    foregroundColor: accentColor,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Cancelar',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 18),

        // Enlace a sin correo institucional
        Center(
          child: TextButton(
            onPressed: isBusy ? null : _handleOpenNoInstitutional,
            style: TextButton.styleFrom(
              foregroundColor: accentColor,
            ),
            child: Text(
              '¿Sin correo institucional?',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.underline,
                color: isDark
                    ? ZanateColors.darkTextSecondary
                    : ZanateColors.zanateBlack,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildModalBody(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMobile = Responsive.isMobile(context);

    return Container(
      decoration: BoxDecoration(
        color: ZanateColors.bg(isDark),
        borderRadius: isMobile
            ? const BorderRadius.vertical(top: Radius.circular(20))
            : BorderRadius.circular(20),
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.all(isMobile ? 20 : 28),
        child: _buildAuthContent(context, isDark: isDark, showLogoBadge: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isModal) {
      if (Responsive.isMobile(context)) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: _buildModalBody(context),
        );
      } else {
        return _buildModalBody(context);
      }
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = ZanateColors.bg(isDark);
    final textPrimary = ZanateColors.textPrimary(isDark);

    return Scaffold(
      backgroundColor: bgColor,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 780;

          if (isWide) {
            return Row(
              children: [
                const Expanded(
                  flex: 11,
                  child: _AuthBrandPanel(),
                ),
                Expanded(
                  flex: 9,
                  child: Container(
                    color: bgColor,
                    child: SafeArea(
                      child: Stack(
                        children: [
                          Positioned(
                            top: 16,
                            left: 16,
                            child: IconButton(
                              onPressed: () => Navigator.of(context).pop(false),
                              tooltip: 'Regresar',
                              icon: Icon(
                                PhosphorIconsBold.caretLeft,
                                size: 22,
                                color: textPrimary,
                              ),
                            ),
                          ),
                          Center(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(
                                32,
                                64,
                                32,
                                56,
                              ),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 410),
                                child: _AuthEntranceTransition(
                                  child: _buildAuthContent(
                                    context,
                                    isDark: isDark,
                                    showLogoBadge: false,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const Positioned(
                            right: 28,
                            bottom: 10,
                            child: _AuthTrebolCreditBadge(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          }

          return SafeArea(
            child: LayoutBuilder(
              builder: (context, mobileConstraints) {
                final logoSize = math.min(
                  118.0,
                  math.max(82.0, mobileConstraints.maxHeight * 0.14),
                );
                final isCompactHeight = mobileConstraints.maxHeight < 680;

                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: mobileConstraints.maxHeight,
                    ),
                    child: IntrinsicHeight(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 8, bottom: 4),
                              child: Row(
                                children: [
                                  IconButton(
                                    icon: Icon(
                                      PhosphorIconsBold.caretLeft,
                                      size: 22,
                                      color: textPrimary,
                                    ),
                                    tooltip: 'Regresar',
                                    onPressed: () =>
                                        Navigator.of(context).pop(false),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 420,
                                  ),
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      top: isCompactHeight ? 8 : 14,
                                      bottom: isCompactHeight ? 12 : 20,
                                    ),
                                    child: _AuthEntranceTransition(
                                      child: _buildAuthContent(
                                        context,
                                        isDark: isDark,
                                        showLogoBadge: true,
                                        logoSize: logoSize,
                                        isCompact: isCompactHeight,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const Padding(
                              padding: EdgeInsets.only(top: 10, bottom: 8),
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: _AuthTrebolCreditBadge(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _AuthEntranceTransition extends StatefulWidget {
  final Widget child;

  const _AuthEntranceTransition({required this.child});

  @override
  State<_AuthEntranceTransition> createState() =>
      _AuthEntranceTransitionState();
}

class _AuthEntranceTransitionState extends State<_AuthEntranceTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _curved;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    )..forward();
    _curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.03),
      end: Offset.zero,
    ).animate(_curved);
  }

  @override
  void dispose() {
    _curved.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _curved,
      child: SlideTransition(
        position: _slide,
        child: widget.child,
      ),
    );
  }
}

class _AuthBrandPanel extends StatelessWidget {
  const _AuthBrandPanel();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = ZanateColors.textPrimary(isDark);
    final textSecondary = ZanateColors.textSecondary(isDark);

    return Container(
      color: ZanateColors.bg(isDark),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final logoSize = math.min(
              400.0,
              math.max(190.0, constraints.maxHeight * 0.44),
            );
            final taglineSize = constraints.maxHeight < 700 ? 30.0 : 38.0;
            final baseStyle = GoogleFonts.outfit(
              fontSize: taglineSize,
              fontWeight: FontWeight.w700,
              height: 1.08,
              letterSpacing: -0.6,
              color: textSecondary,
            );

            return Stack(
              children: [
                Align(
                  alignment: const Alignment(0, -0.35),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 36),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: logoSize,
                          height: logoSize,
                          child: Image.asset(
                            'assets/images/zanate_logo.png',
                            fit: BoxFit.contain,
                            cacheWidth: resolveImageCacheExtent(
                              context,
                              logoSize,
                              maxPhysicalExtent: 800,
                            ),
                            semanticLabel: 'Logo de Zanate',
                            errorBuilder: (context, error, stackTrace) => Icon(
                              PhosphorIconsRegular.bird,
                              size: logoSize * 0.6,
                              color: textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Zanate',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.croissantOne(
                            fontSize: 56,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                            color: textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 36,
                  bottom: 28,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Explora', style: baseStyle),
                      Text('lo que se', style: baseStyle),
                      Text('vive en', style: baseStyle),
                      const SizedBox(height: 2),
                      IntrinsicWidth(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'la USAC',
                              maxLines: 1,
                              softWrap: false,
                              style: GoogleFonts.outfit(
                                fontSize: taglineSize + 2,
                                fontWeight: FontWeight.w800,
                                height: 1.08,
                                letterSpacing: -0.6,
                                color: textPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              height: 4.5,
                              decoration: BoxDecoration(
                                color: ZanateColors.zanateEyeYellow,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AuthTrebolCreditBadge extends StatelessWidget {
  const _AuthTrebolCreditBadge();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = ZanateColors.textPrimary(isDark);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          'assets/images/Logo Trébol Asociados_sinFondo.png',
          width: 24,
          height: 24,
          cacheWidth: resolveImageCacheExtent(context, 24),
          fit: BoxFit.contain,
          color: fg,
          colorBlendMode: BlendMode.srcIn,
          semanticLabel: 'Logo de Trebol4Devop',
          errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
        ),
        const SizedBox(width: 7),
        Text(
          'Trebol4Devop',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: fg,
            letterSpacing: 0.2,
          ),
        ),
      ],
    );
  }
}
