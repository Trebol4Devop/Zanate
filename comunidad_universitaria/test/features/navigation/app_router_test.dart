import 'package:comunidad_universitaria/core/config/app_theme.dart';
import 'package:comunidad_universitaria/features/forum/screens/forum_screen.dart';
import 'package:comunidad_universitaria/features/groups/screens/groups_screen.dart';
import 'package:comunidad_universitaria/features/map/screens/campus_map_screen.dart';
import 'package:comunidad_universitaria/features/marketplace/screens/marketplace_screen.dart';
import 'package:comunidad_universitaria/features/navigation/app_router.dart';
import 'package:comunidad_universitaria/features/onboarding/screens/welcome_screen.dart';
import 'package:comunidad_universitaria/features/onboarding/state/session_controller.dart';
import 'package:comunidad_universitaria/features/sso/screens/sso_authorize_screen.dart';
import 'package:comunidad_universitaria/features/verification/state/verification_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../helpers/test_setup.dart';
import '../onboarding/session_controller_test.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setupTestLifecycle();

  Widget buildRoutedApp({
    required GoRouter router,
    String alias = 'Estudiante #202',
    bool isDarkMode = false,
  }) {
    return AppShellScope(
      activeAlias: alias,
      onAliasChanged: (_) {},
      onToggleTheme: () {},
      isDarkMode: isDarkMode,
      child: MaterialApp.router(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,
        routerConfig: router,
      ),
    );
  }

  group('AppRouter & StatefulShellRoute Tests', () {
    testWidgets(
      'Abrir /grupos directamente monta solo GroupsScreen de forma perezosa',
      (tester) async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final session = SessionController(
          api: FakeAuthApi(),
          getGuestMode: () async => true,
          setGuestMode: (_) async {},
        );
        await session.bootstrap();
        final verification = VerificationController();
        final router = createAppRouter(
          sessionController: session,
          verificationController: verification,
          initialLocation: AppRoutes.grupos,
        );
        addTearDown(router.dispose);
        addTearDown(session.dispose);
        addTearDown(verification.dispose);

        await tester.pumpWidget(buildRoutedApp(router: router));
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.grupos,
        );
        expect(find.byType(GroupsScreen), findsOneWidget);
        expect(find.byType(ForumScreen, skipOffstage: false), findsNothing);
        expect(find.byType(CampusMapScreen, skipOffstage: false), findsNothing);
        expect(
          find.byType(MarketplaceScreen, skipOffstage: false),
          findsNothing,
        );
      },
    );

    testWidgets(
      'Abrir /marketplace o /mapa directamente redirige a /foro sin montar MarketplaceScreen ni CampusMapScreen',
      (tester) async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final session = SessionController(
          api: FakeAuthApi(),
          getGuestMode: () async => true,
          setGuestMode: (_) async {},
        );
        await session.bootstrap();
        final verification = VerificationController();
        final router = createAppRouter(
          sessionController: session,
          verificationController: verification,
          initialLocation: AppRoutes.marketplace,
        );
        addTearDown(router.dispose);
        addTearDown(session.dispose);
        addTearDown(verification.dispose);

        await tester.pumpWidget(buildRoutedApp(router: router));
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.foro,
        );
        expect(find.byType(ForumScreen), findsOneWidget);
        expect(
          find.byType(MarketplaceScreen, skipOffstage: false),
          findsNothing,
        );
        expect(find.byType(GroupsScreen, skipOffstage: false), findsNothing);
        expect(find.byType(CampusMapScreen, skipOffstage: false), findsNothing);
        expect(find.bySemanticsLabel('Mapa'), findsNothing);
        expect(find.bySemanticsLabel('Marketplace'), findsNothing);
      },
    );

    testWidgets(
      'Cambiar de pestaña actualiza la URL, monta perezosamente y bloquea /mapa y /marketplace',
      (tester) async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final session = SessionController(
          api: FakeAuthApi(),
          getGuestMode: () async => true,
          setGuestMode: (_) async {},
        );
        await session.bootstrap();
        final verification = VerificationController();
        final router = createAppRouter(
          sessionController: session,
          verificationController: verification,
          initialLocation: AppRoutes.grupos,
        );
        addTearDown(router.dispose);
        addTearDown(session.dispose);
        addTearDown(verification.dispose);

        await tester.pumpWidget(buildRoutedApp(router: router));
        await tester.pumpAndSettle();

        expect(find.byType(GroupsScreen), findsOneWidget);
        expect(find.bySemanticsLabel('Mapa'), findsNothing);
        expect(find.bySemanticsLabel('Marketplace'), findsNothing);

        await tester.tap(find.bySemanticsLabel('Foro'));
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.foro,
        );
        expect(find.byType(ForumScreen), findsOneWidget);
        expect(
          find.byType(GroupsScreen, skipOffstage: false),
          findsOneWidget,
        );
        expect(
          find.byType(MarketplaceScreen, skipOffstage: false),
          findsNothing,
        );
        expect(find.byType(CampusMapScreen, skipOffstage: false), findsNothing);

        // Simular cambio de URL directo a rutas desactivadas (ej. /mapa o /marketplace)
        router.go(AppRoutes.mapa);
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.foro,
        );
        expect(find.byType(CampusMapScreen, skipOffstage: false), findsNothing);

        router.go(AppRoutes.marketplace);
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.foro,
        );
        expect(
          find.byType(MarketplaceScreen, skipOffstage: false),
          findsNothing,
        );
      },
    );

    testWidgets(
      'Preserva redirect al pasar por /welcome y regresa a /grupos tras continuar como invitado',
      (tester) async {
        tester.view.physicalSize = const Size(400, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final session = SessionController(
          api: FakeAuthApi(),
          getGuestMode: () async => false,
          setGuestMode: (_) async {},
        );
        final verification = VerificationController();
        final router = createAppRouter(
          sessionController: session,
          verificationController: verification,
          initialLocation: AppRoutes.grupos,
        );
        addTearDown(router.dispose);
        addTearDown(session.dispose);
        addTearDown(verification.dispose);

        await tester.pumpWidget(buildRoutedApp(router: router));
        await tester.pump();

        // Mientras está en loading, conserva el parámetro redirect
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.loading,
        );
        expect(
          router.routerDelegate.currentConfiguration.uri
              .queryParameters['redirect'],
          AppRoutes.grupos,
        );

        await session.bootstrap();
        await tester.pumpAndSettle();

        // Sin sesión: redirige a /welcome?redirect=/grupos
        expect(find.byType(WelcomeScreen), findsOneWidget);
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.welcome,
        );
        expect(
          router.routerDelegate.currentConfiguration.uri
              .queryParameters['redirect'],
          AppRoutes.grupos,
        );

        await session.continueAsGuest();
        await tester.pumpAndSettle();

        // Al entrar como invitado regresa exactamente a /grupos
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.grupos,
        );
        expect(find.byType(GroupsScreen), findsOneWidget);
        expect(find.byType(ForumScreen, skipOffstage: false), findsNothing);
      },
    );

    testWidgets(
      'Ruta /auth/authorize omite redirección de onboarding y muestra SsoAuthorizeScreen',
      (tester) async {
        final session = SessionController(
          api: FakeAuthApi(),
          getGuestMode: () async => false,
          setGuestMode: (_) async {},
        );
        await session.bootstrap();
        final verification = VerificationController();
        final router = createAppRouter(
          sessionController: session,
          verificationController: verification,
          initialLocation:
              '${AppRoutes.ssoAuthorize}?client_id=pemtree&redirect_uri=http://localhost:5173/auth/callback&state=abc123',
        );
        addTearDown(router.dispose);
        addTearDown(session.dispose);
        addTearDown(verification.dispose);

        await tester.pumpWidget(buildRoutedApp(router: router));
        await tester.pumpAndSettle();

        expect(find.byType(SsoAuthorizeScreen), findsOneWidget);
      },
    );
  });
}
