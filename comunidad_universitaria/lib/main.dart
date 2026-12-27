import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';
import 'package:toastification/toastification.dart';
import 'core/config/app_theme.dart';
import 'core/config/supabase_config.dart';
import 'core/services/local_storage_service.dart';
import 'core/services/profile_service.dart';
import 'features/navigation/app_router.dart';
import 'features/onboarding/state/session_controller.dart';
import 'features/verification/state/verification_controller.dart';

void main() async {
  final widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);
  usePathUrlStrategy();

  try {
    // Initialize Supabase client
    await SupabaseConfig.initialize();

    // Load or generate default student pseudonym
    final initialAlias = await LocalStorageService.getOrGenerateAlias();
    final initialIsDarkMode = await LocalStorageService.isDarkMode();

    runApp(
      ComunidadUSACApp(
        initialAlias: initialAlias,
        initialIsDarkMode: initialIsDarkMode,
      ),
    );
  } finally {
    FlutterNativeSplash.remove();
  }
}

class ComunidadUSACApp extends StatefulWidget {
  final String initialAlias;
  final bool initialIsDarkMode;

  const ComunidadUSACApp({
    super.key,
    required this.initialAlias,
    this.initialIsDarkMode = false,
  });

  @override
  State<ComunidadUSACApp> createState() => _ComunidadUSACAppState();
}

class _ComunidadUSACAppState extends State<ComunidadUSACApp> {
  late String _activeAlias;
  late ThemeMode _themeMode;
  late final SessionController _sessionController;
  late final VerificationController _verificationController;
  late final GoRouter _router;
  bool _checkingPendingSso = false;

  @override
  void initState() {
    super.initState();
    _activeAlias = widget.initialAlias;
    _themeMode = widget.initialIsDarkMode ? ThemeMode.dark : ThemeMode.light;
    SystemChrome.setSystemUIOverlayStyle(
      AppTheme.systemUiOverlayStyleFor(widget.initialIsDarkMode),
    );
    _sessionController = SessionController();
    _sessionController.addListener(_handleSessionChanged);
    unawaited(
      _sessionController.bootstrap().then((_) {
        _resumePendingSsoIfNeeded();
      }),
    );
    _verificationController = VerificationController()..loadStatus();
    _router = createAppRouter(
      sessionController: _sessionController,
      verificationController: _verificationController,
    );
    _syncAccountAlias();
  }

  void _handleSessionChanged() {
    if (_sessionController.isAuthenticated) {
      unawaited(_resumePendingSsoIfNeeded());
    }
  }

  Future<void> _resumePendingSsoIfNeeded() async {
    if (_checkingPendingSso ||
        !mounted ||
        !_sessionController.isAuthenticated) {
      return;
    }
    _checkingPendingSso = true;
    try {
      final currentPath =
          _router.routerDelegate.currentConfiguration.uri.path;
      if (currentPath == AppRoutes.ssoAuthorize) {
        await LocalStorageService.clearPendingSsoRequest();
        return;
      }

      final pending = await LocalStorageService.consumePendingSsoRequest();
      if (pending == null || !mounted) return;

      final target = Uri(
        path: AppRoutes.ssoAuthorize,
        queryParameters: {
          'client_id': pending.clientId,
          if (pending.redirectUri != null && pending.redirectUri!.isNotEmpty)
            'redirect_uri': pending.redirectUri!,
          'state': pending.state,
        },
      ).toString();
      _router.go(target);
    } finally {
      _checkingPendingSso = false;
    }
  }

  Future<void> _syncAccountAlias() async {
    final remoteAlias = await ProfileService.fetchAccountAlias();
    if (mounted &&
        remoteAlias != null &&
        remoteAlias.isNotEmpty &&
        remoteAlias != _activeAlias) {
      setState(() {
        _activeAlias = remoteAlias;
      });
    }
  }

  @override
  void dispose() {
    _sessionController.removeListener(_handleSessionChanged);
    _router.dispose();
    _sessionController.dispose();
    _verificationController.dispose();
    super.dispose();
  }

  void _updateAlias(String newAlias) {
    setState(() {
      _activeAlias = newAlias;
    });
  }

  Future<void> _toggleTheme() async {
    final nextMode = _themeMode == ThemeMode.light
        ? ThemeMode.dark
        : ThemeMode.light;
    final isDark = nextMode == ThemeMode.dark;
    SystemChrome.setSystemUIOverlayStyle(
      AppTheme.systemUiOverlayStyleFor(isDark),
    );
    setState(() => _themeMode = nextMode);
    await LocalStorageService.saveThemeMode(isDark);
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = _themeMode == ThemeMode.dark;
    final overlayStyle = AppTheme.systemUiOverlayStyleFor(isDarkMode);

    return AppShellScope(
      activeAlias: _activeAlias,
      onAliasChanged: _updateAlias,
      onToggleTheme: _toggleTheme,
      isDarkMode: isDarkMode,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlayStyle,
        child: ToastificationWrapper(
          child: MaterialApp.router(
            title: 'Zanate',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: _themeMode,
            scrollBehavior: const AppScrollBehavior(),
            routerConfig: _router,
          ),
        ),
      ),
    );
  }
}

/// Permite scroll fluido con mouse (drag & wheel), touch, trackpad y stylus en todas las interfaces
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
  };
}
