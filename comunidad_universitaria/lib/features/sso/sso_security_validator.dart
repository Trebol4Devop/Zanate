/// Configuración declarativa de un cliente SSO autorizado.
class SsoClientConfig {
  final String clientId;
  final String displayName;
  final String description;
  final List<String> allowedDomainSuffixes;
  final String productionCallbackPath;
  final String? defaultLocalRedirectUri;
  final List<String> permissions;
  final bool allowNetlifyDeployPreviews;
  final String? logoAssetPath;

  const SsoClientConfig({
    required this.clientId,
    required this.displayName,
    required this.description,
    required this.allowedDomainSuffixes,
    this.productionCallbackPath = '/auth/callback',
    this.defaultLocalRedirectUri,
    required this.permissions,
    this.allowNetlifyDeployPreviews = false,
    this.logoAssetPath,
  });
}

class SsoSecurityValidator {
  /// Allowed hosts for local development
  static const Set<String> allowedLocalhostHosts = {'localhost', '127.0.0.1'};

  /// Allowed domain suffixes for PEMTREE in production / preview.
  /// Se usa el host completo de PEMTREE (no `netlify.app` a secas) para que
  /// un sitio ajeno como `evil.netlify.app` no pueda recibir tokens de sesión.
  /// Los previews de Netlify tienen la forma `<deploy>--pemtree.netlify.app`,
  /// que sí termina en `.pemtree.netlify.app`.
  static const List<String> allowedDomainSuffixes = [
    'pemtree.netlify.app',
    'pemtree.com',
    'pemtree.app',
    'pemtree.org',
  ];

  /// Única ruta válida del callback en producción.
  static const String productionCallbackPath = '/auth/callback';

  /// Default exact local redirect URI for PEMTREE in development
  static const String defaultLocalRedirectUri =
      'http://localhost:5173/auth/callback';

  /// Registro de clientes externos autorizados para SSO.
  static const Map<String, SsoClientConfig> registeredClients = {
    'pemtree': SsoClientConfig(
      clientId: 'pemtree',
      displayName: 'PEMTREE',
      description: 'Consulta tu perfil y te permite calificar secciones.',
      allowedDomainSuffixes: allowedDomainSuffixes,
      productionCallbackPath: productionCallbackPath,
      defaultLocalRedirectUri: defaultLocalRedirectUri,
      allowNetlifyDeployPreviews: true,
      logoAssetPath: 'assets/images/Logo Trébol Asociados_sinFondo.png',
      permissions: [
        'Ver tu identificador y alias verificado',
        'Emitir votos y evaluaciones de secciones',
        'Mantener sesión activa en PEMTREE',
      ],
    ),
  };

  /// Resuelve la configuración de un cliente por su identificador.
  static SsoClientConfig? resolveClient(String? clientId) {
    if (clientId == null) return null;
    final normalized = clientId.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    return registeredClients[normalized];
  }

  /// Indica si el identificador del cliente está registrado.
  static bool isValidClientId(String? clientId) =>
      resolveClient(clientId) != null;

  /// Exige que el parámetro state no sea nulo ni vacío ni contenga solo espacios.
  /// Requisito indispensable para mitigar ataques CSRF en OAuth2 / SSO.
  static bool isValidState(String? state) {
    if (state == null) return false;
    return state.trim().isNotEmpty;
  }

  /// Validates that the redirectUri strictly belongs to authorized origins
  /// (Open Redirect Protection), without any asterisks or wildcards.
  static bool isValidRedirectUri(
    String? uriString, {
    String? clientId,
    bool allowEmptyDefault = true,
  }) {
    final trimmed = uriString?.trim() ?? '';
    if (trimmed.isEmpty && !allowEmptyDefault) {
      return false;
    }

    final SsoClientConfig? clientConfig =
        clientId != null ? resolveClient(clientId) : null;
    if (clientId != null && clientConfig == null) {
      return false;
    }

    final fallbackUri =
        clientConfig?.defaultLocalRedirectUri ?? defaultLocalRedirectUri;
    final effectiveUri = trimmed.isEmpty ? fallbackUri : trimmed;

    // Strictly reject wildcards or asterisks in the redirect URL
    if (effectiveUri.contains('*')) return false;

    // Reject escape characters or control codes
    if (effectiveUri.contains('\\') ||
        effectiveUri.contains('\r') ||
        effectiveUri.contains('\n')) {
      return false;
    }

    final uri = Uri.tryParse(effectiveUri);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) return false;

    // Reject base redirect URIs that already contain fragments
    if (uri.hasFragment) return false;

    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.toLowerCase();

    // Prevent userInfo spoofing (e.g. https://evil.com@attacker.com)
    if (uri.userInfo.isNotEmpty) return false;

    // Prevent trailing dot DNS bypasses
    if (host.endsWith('.')) return false;

    final clientsToCheck = clientConfig != null
        ? [clientConfig]
        : registeredClients.values.toList();

    // 1. Localhost development
    if (allowedLocalhostHosts.contains(host)) {
      if (scheme != 'http' && scheme != 'https') return false;
      return clientsToCheck.any((c) => uri.path == c.productionCallbackPath);
    }

    // 2. Production / Preview domains (MUST be HTTPS with standard port)
    if (scheme != 'https') return false;
    if (uri.hasPort && uri.port != 443) return false;

    for (final client in clientsToCheck) {
      if (uri.path != client.productionCallbackPath) continue;
      for (final domain in client.allowedDomainSuffixes) {
        final isNetlifyPreviewHost =
            client.allowNetlifyDeployPreviews &&
            domain == 'pemtree.netlify.app';
        final hostMatches = isNetlifyPreviewHost
            ? (host == domain || host.endsWith('--$domain'))
            : (host == domain || host.endsWith('.$domain'));
        if (hostMatches) {
          return true;
        }
      }
    }

    return false;
  }

  /// Builds the success redirect URL with access_token and refresh_token
  /// inside the hash fragment (#), preserving the state parameter.
  /// Uses exactly the redirect_uri provided or http://localhost:5173/auth/callback in development.
  static String buildSuccessRedirectUrl({
    required String redirectUri,
    required String accessToken,
    required String refreshToken,
    required String? state,
    String tokenType = 'bearer',
    int? expiresIn,
  }) {
    if (!isValidState(state)) {
      throw ArgumentError(
        'El parámetro state es obligatorio para prevenir ataques CSRF.',
      );
    }

    final cleanRedirect = redirectUri.trim().isEmpty
        ? defaultLocalRedirectUri
        : redirectUri.trim();
    final baseUri = Uri.parse(cleanRedirect);
    final params = <String, String>{
      'access_token': accessToken,
      'refresh_token': refreshToken,
      'token_type': tokenType,
      if (expiresIn != null) 'expires_in': expiresIn.toString(),
      'state': state!.trim(),
    };

    final hashQuery = params.entries
        .map(
          (e) =>
              '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}',
        )
        .join('&');

    final existingFragment = baseUri.fragment;
    final finalFragment = existingFragment.isNotEmpty
        ? '$existingFragment&$hashQuery'
        : hashQuery;

    return baseUri.replace(fragment: finalFragment).toString();
  }

  /// Builds the cancel redirect URL with error info inside the hash fragment (#),
  /// preserving the state parameter.
  /// Uses exactly the redirect_uri provided or http://localhost:5173/auth/callback in development.
  static String buildCancelRedirectUrl({
    required String redirectUri,
    required String? state,
    String error = 'access_denied',
    String errorDescription = 'El usuario canceló la autorización',
  }) {
    if (!isValidState(state)) {
      throw ArgumentError(
        'El parámetro state es obligatorio para prevenir ataques CSRF.',
      );
    }

    final cleanRedirect = redirectUri.trim().isEmpty
        ? defaultLocalRedirectUri
        : redirectUri.trim();
    final baseUri = Uri.parse(cleanRedirect);
    final params = <String, String>{
      'error': error,
      'error_description': errorDescription,
      'state': state!.trim(),
    };

    final hashQuery = params.entries
        .map(
          (e) =>
              '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}',
        )
        .join('&');

    final existingFragment = baseUri.fragment;
    final finalFragment = existingFragment.isNotEmpty
        ? '$existingFragment&$hashQuery'
        : hashQuery;

    return baseUri.replace(fragment: finalFragment).toString();
  }
}
