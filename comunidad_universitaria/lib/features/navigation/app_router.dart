import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../forum/screens/forum_screen.dart';
import '../forum/screens/shared_post_screen.dart';
import '../groups/screens/group_detail_screen.dart';
import '../groups/screens/groups_screen.dart';
import '../map/screens/campus_map_screen.dart';
import '../marketplace/marketplace_theme.dart';
import '../marketplace/screens/marketplace_screen.dart';
import '../marketplace/screens/product_detail_screen.dart';
import '../onboarding/screens/welcome_screen.dart';
import '../onboarding/state/session_controller.dart';
import '../onboarding/widgets/auth_gate.dart';
import '../shared/widgets/skeleton_widgets.dart';
import '../sso/screens/sso_authorize_screen.dart';
import '../verification/state/verification_controller.dart';
import '../verification/widgets/verification_gate.dart';
import 'app_shell.dart';

/// Rutas de nivel superior soportadas por el router declarativo de Zanate.
abstract final class AppRoutes {
  static const String foro = '/foro';
  static const String grupos = '/grupos';
  static const String mapa = '/mapa';
  static const String marketplace = '/marketplace';
  static const String welcome = '/welcome';
  static const String loading = '/loading';
  static const String ssoAuthorize = '/auth/authorize';

  /// Ruta para abrir una publicación específica compartida por enlace.
  static String foroPost(String postId) => '$foro/${Uri.encodeComponent(postId)}';

  /// Ruta para abrir un grupo específico compartido por enlace.
  static String grupoDetail(String groupId) =>
      '$grupos/${Uri.encodeComponent(groupId)}';

  /// Ruta para abrir un producto o servicio específico del Marketplace.
  static String marketplaceItem(String itemId) =>
      '$marketplace/${Uri.encodeComponent(itemId)}';

  /// Devuelve `true` si [path] corresponde a un enlace de publicación `/foro/:postId`.
  static bool isForoPostPath(String path) {
    final segments = Uri.tryParse(path)?.pathSegments ?? const [];
    return segments.length == 2 &&
        segments.first == 'foro' &&
        segments.last.trim().isNotEmpty;
  }

  /// Devuelve `true` si [path] corresponde a un enlace de grupo `/grupos/:groupId`.
  static bool isGrupoDetailPath(String path) {
    final segments = Uri.tryParse(path)?.pathSegments ?? const [];
    return segments.length == 2 &&
        segments.first == 'grupos' &&
        segments.last.trim().isNotEmpty;
  }

  /// Devuelve `true` si [path] corresponde a un enlace de producto `/marketplace/:itemId`.
  static bool isMarketplaceItemPath(String path) {
    final segments = Uri.tryParse(path)?.pathSegments ?? const [];
    return segments.length == 2 &&
        segments.first == 'marketplace' &&
        segments.last.trim().isNotEmpty;
  }

  /// Rutas correspondientes a las pestañas principales de [AppShell], en su orden visual.
  static const List<String> shellOrder = [
    foro,
    grupos,
    mapa,
    marketplace,
  ];

  static const Set<String> shellPaths = {
    foro,
    grupos,
    mapa,
    marketplace,
  };

  /// Normaliza un destino solicitado y devuelve una ruta válida (pestaña, `/foro/:postId` o `/grupos/:groupId`).
  static String normalizeShellTarget(String? candidate) {
    if (candidate == null || candidate.isEmpty) return foro;
    final parsed = Uri.tryParse(candidate);
    final path = parsed?.path ?? candidate;
    if (shellPaths.contains(path) ||
        isForoPostPath(path) ||
        isGrupoDetailPath(path) ||
        isMarketplaceItemPath(path)) {
      return path;
    }
    return foro;
  }
}

/// Provee de forma reactiva el alias activo, el modo de tema y sus callbacks
/// a las rutas declarativas sin tener que reconstruir la instancia de [GoRouter].
class AppShellScope extends InheritedWidget {
  final String activeAlias;
  final Function(String newAlias) onAliasChanged;
  final VoidCallback onToggleTheme;
  final bool isDarkMode;

  const AppShellScope({
    super.key,
    required this.activeAlias,
    required this.onAliasChanged,
    required this.onToggleTheme,
    required this.isDarkMode,
    required super.child,
  });

  static AppShellScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppShellScope>();
    assert(scope != null, 'No AppShellScope found in context');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppShellScope oldWidget) {
    return activeAlias != oldWidget.activeAlias ||
        isDarkMode != oldWidget.isDarkMode ||
        onAliasChanged != oldWidget.onAliasChanged ||
        onToggleTheme != oldWidget.onToggleTheme;
  }
}

/// Contenedor perezoso para las ramas de [StatefulShellRoute.indexedStack].
/// Solo monta e inicializa las pestañas que han sido visitadas al menos una vez.
class _LazyBranchContainer extends StatefulWidget {
  final int currentIndex;
  final List<Widget> children;

  const _LazyBranchContainer({
    required this.currentIndex,
    required this.children,
  });

  @override
  State<_LazyBranchContainer> createState() => _LazyBranchContainerState();
}

class _LazyBranchContainerState extends State<_LazyBranchContainer> {
  late final Set<int> _visitedTabs = {widget.currentIndex};

  @override
  void didUpdateWidget(covariant _LazyBranchContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    _visitedTabs.add(widget.currentIndex);
  }

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: widget.currentIndex,
      children: [
        for (int i = 0; i < widget.children.length; i++)
          _visitedTabs.contains(i)
              ? ExcludeSemantics(
                  excluding: widget.currentIndex != i,
                  child: widget.children[i],
                )
              : const SizedBox.shrink(),
      ],
    );
  }
}

/// Crea el [GoRouter] principal de la aplicación con soporte de URLs limpias,
/// redirección de autenticación preservando destino y ramas con carga perezosa.
GoRouter createAppRouter({
  required SessionController sessionController,
  required VerificationController verificationController,
  String? initialLocation,
}) {
  return GoRouter(
    initialLocation: initialLocation,
    refreshListenable: sessionController,
    redirect: (context, state) {
      final path = state.uri.path;

      if (path == AppRoutes.ssoAuthorize) {
        return null;
      }

      String resolveTarget() {
        final redirectParam = state.uri.queryParameters['redirect'];
        if (redirectParam != null && redirectParam.isNotEmpty) {
          return AppRoutes.normalizeShellTarget(redirectParam);
        }
        return AppRoutes.normalizeShellTarget(path);
      }

      switch (sessionController.phase) {
        case SessionPhase.loading:
          if (path == AppRoutes.loading) return null;
          final target = resolveTarget();
          return Uri(
            path: AppRoutes.loading,
            queryParameters: target == AppRoutes.foro ? null : {'redirect': target},
          ).toString();

        case SessionPhase.unauthenticated:
          if (path == AppRoutes.welcome) return null;
          final target = resolveTarget();
          return Uri(
            path: AppRoutes.welcome,
            queryParameters: target == AppRoutes.foro ? null : {'redirect': target},
          ).toString();

        case SessionPhase.authenticated:
        case SessionPhase.guest:
          if (path == AppRoutes.welcome ||
              path == AppRoutes.loading ||
              path == '/') {
            return resolveTarget();
          }
          if (!AppRoutes.shellPaths.contains(path) &&
              !AppRoutes.isForoPostPath(path) &&
              !AppRoutes.isGrupoDetailPath(path) &&
              !AppRoutes.isMarketplaceItemPath(path)) {
            return AppRoutes.foro;
          }
          return null;
      }
    },
    routes: [
      GoRoute(
        path: '${AppRoutes.foro}/:postId',
        builder: (context, state) {
          final scope = AppShellScope.of(context);
          final postId = state.pathParameters['postId'] ?? '';
          return AuthGate(
            sessionController: sessionController,
            verificationController: verificationController,
            child: VerificationGate(
              controller: verificationController,
              child: SharedPostScreen(
                postId: postId,
                activeAlias: scope.activeAlias,
              ),
            ),
          );
        },
      ),
      GoRoute(
        path: '${AppRoutes.grupos}/:groupId',
        builder: (context, state) {
          final groupId = state.pathParameters['groupId'] ?? '';
          return AuthGate(
            sessionController: sessionController,
            verificationController: verificationController,
            child: VerificationGate(
              controller: verificationController,
              child: GroupDetailScreen(
                groupId: groupId,
              ),
            ),
          );
        },
      ),
      GoRoute(
        path: '${AppRoutes.marketplace}/:itemId',
        builder: (context, state) {
          final itemId = state.pathParameters['itemId'] ?? '';
          return AuthGate(
            sessionController: sessionController,
            verificationController: verificationController,
            child: VerificationGate(
              controller: verificationController,
              child: ProductDetailScreen(
                itemId: itemId,
              ),
            ),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.loading,
        builder: (context, state) => const AppBootSkeleton(),
      ),
      GoRoute(
        path: AppRoutes.welcome,
        builder: (context, state) {
          return SessionScope(
            controller: sessionController,
            child: WelcomeScreen(
              verificationController: verificationController,
              sessionController: sessionController,
            ),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.ssoAuthorize,
        builder: (context, state) {
          final scope = AppShellScope.of(context);
          final params = Map<String, String>.from(state.uri.queryParameters);
          if (kIsWeb) {
            Uri.base.queryParameters.forEach((k, v) {
              params.putIfAbsent(k, () => v);
            });
            if (Uri.base.fragment.isNotEmpty) {
              final frag = Uri.tryParse(Uri.base.fragment);
              frag?.queryParameters.forEach((k, v) {
                params.putIfAbsent(k, () => v);
              });
            }
          }
          return SsoAuthorizeScreen(
            clientId: params['client_id'],
            redirectUri: params['redirect_uri'],
            state: params['state'],
            activeAlias: scope.activeAlias,
            onAliasChanged: scope.onAliasChanged,
          );
        },
      ),
      StatefulShellRoute(
        builder: (context, state, navigationShell) {
          final scope = AppShellScope.of(context);
          return AuthGate(
            sessionController: sessionController,
            verificationController: verificationController,
            child: VerificationGate(
              controller: verificationController,
              child: AppShell(
                navigationShell: navigationShell,
                activeAlias: scope.activeAlias,
                onAliasChanged: scope.onAliasChanged,
                onToggleTheme: scope.onToggleTheme,
                isDarkMode: scope.isDarkMode,
              ),
            ),
          );
        },
        navigatorContainerBuilder: (context, navigationShell, children) {
          return _LazyBranchContainer(
            currentIndex: navigationShell.currentIndex,
            children: children,
          );
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.foro,
                builder: (context, state) {
                  final scope = AppShellScope.of(context);
                  return ForumScreen(
                    activeAlias: scope.activeAlias,
                    onAliasChanged: scope.onAliasChanged,
                    onToggleTheme: scope.onToggleTheme,
                    isDarkMode: scope.isDarkMode,
                  );
                },
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.grupos,
                builder: (context, state) {
                  final scope = AppShellScope.of(context);
                  return GroupsScreen(
                    activeAlias: scope.activeAlias,
                    onAliasChanged: scope.onAliasChanged,
                    onToggleTheme: scope.onToggleTheme,
                    showFloatingActionButton: false,
                    floatingActionButtonHeroTag: 'shell_groups_screen_fab',
                  );
                },
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.mapa,
                builder: (context, state) {
                  final scope = AppShellScope.of(context);
                  return CampusMapScreen(
                    activeAlias: scope.activeAlias,
                    onAliasChanged: scope.onAliasChanged,
                    onToggleTheme: scope.onToggleTheme,
                  );
                },
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.marketplace,
                builder: (context, state) {
                  final scope = AppShellScope.of(context);
                  return MarketplaceTheme.wrap(
                    context,
                    MarketplaceScreen(
                      activeAlias: scope.activeAlias,
                      onAliasChanged: scope.onAliasChanged,
                      onToggleTheme: scope.onToggleTheme,
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
