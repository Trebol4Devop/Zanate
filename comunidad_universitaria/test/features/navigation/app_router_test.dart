import 'package:comunidad_universitaria/core/config/app_theme.dart';
import 'package:comunidad_universitaria/core/utils/url_utils.dart';
import 'package:comunidad_universitaria/features/forum/screens/forum_screen.dart';
import 'package:comunidad_universitaria/features/forum/screens/shared_post_screen.dart';
import 'package:comunidad_universitaria/features/groups/screens/group_detail_screen.dart';
import 'package:comunidad_universitaria/features/groups/screens/groups_screen.dart';
import 'package:comunidad_universitaria/features/map/screens/campus_map_screen.dart';
import 'package:comunidad_universitaria/features/marketplace/screens/marketplace_screen.dart';
import 'package:comunidad_universitaria/features/marketplace/screens/product_detail_screen.dart';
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
      'Abrir /marketplace directamente monta solo MarketplaceScreen',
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
          AppRoutes.marketplace,
        );
        expect(find.byType(MarketplaceScreen), findsOneWidget);
        expect(find.byType(ForumScreen, skipOffstage: false), findsNothing);
        expect(find.byType(GroupsScreen, skipOffstage: false), findsNothing);
        expect(find.byType(CampusMapScreen, skipOffstage: false), findsNothing);
      },
    );

    testWidgets(
      'Cambiar de pestaña actualiza la URL y monta perezosamente sin desmontar la anterior',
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

        await tester.tap(find.bySemanticsLabel('Marketplace'));
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.marketplace,
        );
        expect(find.byType(MarketplaceScreen), findsOneWidget);
        expect(
          find.byType(GroupsScreen, skipOffstage: false),
          findsOneWidget,
        );
        expect(find.byType(ForumScreen, skipOffstage: false), findsNothing);
        expect(find.byType(CampusMapScreen, skipOffstage: false), findsNothing);

        // Simular cambio de URL directo (ej. Atrás/Adelante del navegador)
        router.go(AppRoutes.mapa);
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.mapa,
        );
        expect(find.byType(CampusMapScreen), findsOneWidget);
        expect(find.byType(ForumScreen, skipOffstage: false), findsNothing);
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

    test('UrlUtils.shouldCopyInsteadOfShare evita mailto en web de escritorio', () {
      expect(
        UrlUtils.shouldCopyInsteadOfShare(
          isWebOverride: true,
          platformOverride: TargetPlatform.linux,
        ),
        isTrue,
      );
      expect(
        UrlUtils.shouldCopyInsteadOfShare(
          isWebOverride: true,
          platformOverride: TargetPlatform.windows,
        ),
        isTrue,
      );
      expect(
        UrlUtils.shouldCopyInsteadOfShare(
          isWebOverride: true,
          platformOverride: TargetPlatform.macOS,
        ),
        isTrue,
      );
      expect(
        UrlUtils.shouldCopyInsteadOfShare(
          isWebOverride: true,
          platformOverride: TargetPlatform.android,
        ),
        isFalse,
      );
      expect(
        UrlUtils.shouldCopyInsteadOfShare(
          isWebOverride: false,
          platformOverride: TargetPlatform.android,
        ),
        isFalse,
      );
    });

    test('UrlUtils.buildSiteUrl usa https://zanate.pages.dev fuera de web y origen real en web', () {
      expect(
        UrlUtils.buildSiteUrl(
          path: '/foro/post-123',
          isWebOverride: false,
          baseOverride: Uri.parse('file:///app'),
        ),
        'https://zanate.pages.dev/foro/post-123',
      );
      expect(
        UrlUtils.buildSiteUrl(
          path: 'foro/post-123',
          isWebOverride: true,
          baseOverride: Uri.parse('https://zanate.pages.dev/foro'),
        ),
        'https://zanate.pages.dev/foro/post-123',
      );
      expect(
        UrlUtils.buildSiteUrl(
          path: '/foro/post-123',
          isWebOverride: true,
          baseOverride: Uri.parse('http://localhost:8080/foro'),
        ),
        'http://localhost:8080/foro/post-123',
      );
    });

    test('AppRoutes reconoce y preserva rutas /foro/:postId', () {
      expect(AppRoutes.foroPost('abc-123'), '/foro/abc-123');
      expect(AppRoutes.isForoPostPath('/foro/abc-123'), isTrue);
      expect(AppRoutes.isForoPostPath('/foro'), isFalse);
      expect(AppRoutes.isForoPostPath('/foro/a/b'), isFalse);
      expect(
        AppRoutes.normalizeShellTarget('/foro/abc-123'),
        '/foro/abc-123',
      );
      expect(AppRoutes.grupoDetail('grp-456'), '/grupos/grp-456');
      expect(AppRoutes.isGrupoDetailPath('/grupos/grp-456'), isTrue);
      expect(AppRoutes.isGrupoDetailPath('/grupos'), isFalse);
      expect(AppRoutes.isGrupoDetailPath('/grupos/a/b'), isFalse);
      expect(
        AppRoutes.normalizeShellTarget('/grupos/grp-456'),
        '/grupos/grp-456',
      );
      expect(AppRoutes.marketplaceItem('item-789'), '/marketplace/item-789');
      expect(AppRoutes.isMarketplaceItemPath('/marketplace/item-789'), isTrue);
      expect(AppRoutes.isMarketplaceItemPath('/marketplace'), isFalse);
      expect(AppRoutes.isMarketplaceItemPath('/marketplace/a/b'), isFalse);
      expect(
        AppRoutes.normalizeShellTarget('/marketplace/item-789'),
        '/marketplace/item-789',
      );
    });

    testWidgets(
      'Abrir /marketplace/:itemId preserva redirect y abre ProductDetailScreen sin barras de AppShell',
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
          initialLocation: AppRoutes.marketplaceItem('item-xyz'),
        );
        addTearDown(router.dispose);
        addTearDown(session.dispose);
        addTearDown(verification.dispose);

        await tester.pumpWidget(buildRoutedApp(router: router));
        await tester.pump();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.loading,
        );
        expect(
          router.routerDelegate.currentConfiguration.uri
              .queryParameters['redirect'],
          '/marketplace/item-xyz',
        );

        await session.bootstrap();
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.welcome,
        );
        expect(
          router.routerDelegate.currentConfiguration.uri
              .queryParameters['redirect'],
          '/marketplace/item-xyz',
        );

        await session.continueAsGuest();
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          '/marketplace/item-xyz',
        );
        expect(find.byType(ProductDetailScreen), findsOneWidget);

        // No debe mostrar barras de AppShell dentro del detalle del producto
        expect(find.bySemanticsLabel('Foro'), findsNothing);
        expect(find.bySemanticsLabel('Grupos'), findsNothing);

        // El botón volver lleva limpio a /marketplace cuando no hay historial previo
        await tester.tap(find.byTooltip('Volver').first);
        await tester.pumpAndSettle();
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.marketplace,
        );
        expect(find.byType(MarketplaceScreen), findsOneWidget);
      },
    );

    testWidgets(
      'Abrir /grupos/:groupId preserva redirect y abre GroupDetailScreen sin barras de AppShell',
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
          initialLocation: AppRoutes.grupoDetail('grp-xyz'),
        );
        addTearDown(router.dispose);
        addTearDown(session.dispose);
        addTearDown(verification.dispose);

        await tester.pumpWidget(buildRoutedApp(router: router));
        await tester.pump();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.loading,
        );
        expect(
          router.routerDelegate.currentConfiguration.uri
              .queryParameters['redirect'],
          '/grupos/grp-xyz',
        );

        await session.bootstrap();
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.welcome,
        );
        expect(
          router.routerDelegate.currentConfiguration.uri
              .queryParameters['redirect'],
          '/grupos/grp-xyz',
        );

        await session.continueAsGuest();
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          '/grupos/grp-xyz',
        );
        expect(find.byType(GroupDetailScreen), findsOneWidget);

        // No debe mostrar barras de AppShell dentro de la vista del grupo
        expect(find.bySemanticsLabel('Foro'), findsNothing);
        expect(find.bySemanticsLabel('Marketplace'), findsNothing);

        // El botón volver lleva limpio a /grupos cuando no hay historial previo
        await tester.tap(find.byTooltip('Volver a grupos'));
        await tester.pumpAndSettle();
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.grupos,
        );
        expect(find.byType(GroupsScreen), findsOneWidget);
      },
    );

    testWidgets(
      'Abrir /foro/:postId preserva redirect en /welcome y abre SharedPostScreen al continuar',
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
          initialLocation: AppRoutes.foroPost('post-xyz'),
        );
        addTearDown(router.dispose);
        addTearDown(session.dispose);
        addTearDown(verification.dispose);

        await tester.pumpWidget(buildRoutedApp(router: router));
        await tester.pump();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.loading,
        );
        expect(
          router.routerDelegate.currentConfiguration.uri
              .queryParameters['redirect'],
          '/foro/post-xyz',
        );

        await session.bootstrap();
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.welcome,
        );
        expect(
          router.routerDelegate.currentConfiguration.uri
              .queryParameters['redirect'],
          '/foro/post-xyz',
        );

        await session.continueAsGuest();
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          '/foro/post-xyz',
        );
        expect(find.byType(SharedPostScreen), findsOneWidget);

        // No debe mostrar barras de AppShell dentro de la publicación
        expect(find.bySemanticsLabel('Grupos'), findsNothing);
        expect(find.bySemanticsLabel('Marketplace'), findsNothing);

        // El botón volver lleva limpio a /foro cuando no hay historial previo
        await tester.tap(find.byTooltip('Volver al foro'));
        await tester.pumpAndSettle();
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.foro,
        );
        expect(find.byType(ForumScreen), findsOneWidget);
      },
    );
  });
}
