import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../constants/anonymous_aliases.dart';
import '../models/marketplace_item.dart';
import '../models/post.dart';
import '../models/user_profile.dart';
import '../models/whatsapp_group.dart';
import 'cache_service.dart';
import 'local_storage_service.dart';
import 'storage_service.dart';
import 'supabase_service.dart';

class AliasException implements Exception {
  final String message;
  final String code;

  const AliasException(this.message, {this.code = 'error'});

  @override
  String toString() => message;
}

class ProfileSetupStatus {
  final String? alias;
  final int? avatarColorIndex;
  final int? avatarIconIndex;

  const ProfileSetupStatus({
    this.alias,
    this.avatarColorIndex,
    this.avatarIconIndex,
  });

  bool get needsAlias => alias == null || alias!.trim().isEmpty;
  bool get needsAvatar => avatarColorIndex == null || avatarIconIndex == null;

  /// Solo muestra el onboarding cuando la cuenta es nueva y aún no tiene alias en DB.
  /// Los perfiles ya creados no se interrumpen ni se modifican.
  bool get needsSetup => needsAlias;
}

class ProfileService {
  static const String termsVersion = 'v1.0-2026';

  /// Notificador global para sincronizar al instante cambios de avatar/perfil en pantallas activas.
  static final ValueNotifier<int> profileRevision = ValueNotifier<int>(0);

  static const String _safePostsColumns =
      'id, title, category, content, author_alias, author_hash, likes, carrera, forum_server_id, image_url, gif_url, video_url, is_pinned, quoted_post_id, reposts_count, shares_count, moderation_status, created_at, comments_count, hot_score, expires_at, deleted_at, is_legal_hold, is_mine';

  static const String _postsFallbackColumns =
      'id, title, category, content, author_alias, author_hash, likes, carrera, forum_server_id, image_url, gif_url, video_url, is_pinned, quoted_post_id, reposts_count, shares_count, moderation_status, created_at, comments_count, hot_score, expires_at, deleted_at, is_legal_hold';

  static const String _safeStudentGroupsColumns =
      'id, title, carrera, curso, section, link, description, author_alias, upvotes, reported_count, shares_count, created_at, image_url, moderation_status, moderation_label, moderation_confidence, moderation_reason, moderated_at, moderated_by, platform, updated_at, deleted_at, is_legal_hold, is_mine';

  static const String _safeMarketplaceItemsColumns =
      'id, title, description, price, is_free, category, facultad, sede, building_code, location_detail, contact_whatsapp, contact_telegram, contact_instagram, contact_messenger, social_links, image_urls, video_url, is_sponsored, sponsor_badge_text, author_alias, upvotes, reported_count, shares_count, status, moderation_status, moderation_label, moderation_confidence, moderation_reason, moderated_at, moderated_by, created_at, updated_at, expires_at, deleted_at, is_legal_hold, seller_public_id, seller_business_name, seller_plan_id, seller_plan_name, seller_badge_text, seller_is_verified, seller_is_on_campus, seller_building_code, is_mine, is_upvoted_by_me, is_bookmarked_by_me';

  static Future<UserProfile> loadProfile() async {
    String? remoteAlias;
    try {
      remoteAlias = await fetchAccountAlias();
    } catch (_) {}

    final local = await LocalStorageService.getUserProfile();
    var result = remoteAlias != null
        ? local.copyWith(alias: remoteAlias)
        : local;

    try {
      final statusMap = await fetchVerificationStatus();
      if (statusMap != null) {
        final isVerified = statusMap['is_verified'] == true;
        result = result.copyWith(isCarneVerified: isVerified);
      }
    } catch (e) {
      debugPrint('Aviso best-effort cargando verificación en profile: $e');
    }
    return result;
  }

  /// Obtiene qué pasos de identidad inicial (alias / avatar) faltan en `profiles`.
  /// Devuelve `null` si no hay sesión remota configurada o no se pudo consultar.
  static Future<ProfileSetupStatus?> fetchProfileSetupStatus() async {
    if (!SupabaseConfig.isConfigured || !SupabaseService.isAuthenticated) {
      return null;
    }
    final uid = SupabaseService.currentUserId;
    if (uid == null) return null;

    try {
      Map<String, dynamic>? res;
      bool hasAvatarColumns = true;
      try {
        res = await SupabaseService.client
            .from('profiles')
            .select('alias, avatar_color_index, avatar_icon_index')
            .eq('id', uid)
            .maybeSingle();
      } on PostgrestException catch (e) {
        if (e.code == '42703') {
          hasAvatarColumns = false;
          res = await SupabaseService.client
              .from('profiles')
              .select('alias')
              .eq('id', uid)
              .maybeSingle();
        } else {
          rethrow;
        }
      }

      final rawAlias = res?['alias']?.toString().trim();
      final alias = (rawAlias != null && rawAlias.isNotEmpty) ? rawAlias : null;
      final rawColor = res?['avatar_color_index'];
      final rawIcon = res?['avatar_icon_index'];
      final colorIdx = rawColor is int
          ? rawColor
          : int.tryParse(rawColor?.toString() ?? '');
      final iconIdx = rawIcon is int
          ? rawIcon
          : int.tryParse(rawIcon?.toString() ?? '');

      if (alias != null) {
        await LocalStorageService.saveAlias(alias);
      }
      if (colorIdx != null && iconIdx != null) {
        await LocalStorageService.saveAvatar(colorIdx, iconIdx);
      }

      return ProfileSetupStatus(
        alias: alias,
        avatarColorIndex: hasAvatarColumns ? colorIdx : 0,
        avatarIconIndex: hasAvatarColumns ? iconIdx : 0,
      );
    } on PostgrestException catch (e) {
      debugPrint(
        'Aviso consultando estado de configuración inicial (${e.code}): ${e.message}',
      );
      return null;
    } catch (e) {
      debugPrint('Error consultando estado de configuración inicial: $e');
      return null;
    }
  }

  /// Guarda de forma persistente el avatar (color e ícono) del perfil actual.
  static Future<void> saveProfileAvatar({
    required int colorIndex,
    required int iconIndex,
  }) async {
    if (SupabaseConfig.isConfigured && SupabaseService.isAuthenticated) {
      final uid = SupabaseService.currentUserId;
      if (uid != null) {
        try {
          await SupabaseService.client
              .from('profiles')
              .update({
                'avatar_color_index': colorIndex,
                'avatar_icon_index': iconIndex,
              })
              .eq('id', uid);
        } on PostgrestException catch (e) {
          if (e.code != '42703') {
            debugPrint(
              'Error guardando avatar en profiles (${e.code}): ${e.message}',
            );
            rethrow;
          }
        }
      }
    }

    await LocalStorageService.saveAvatar(colorIndex, iconIndex);
    await CacheService.invalidateAll('forum_posts');
    await CacheService.invalidateAll('student_groups');
    profileRevision.value++;
  }

  /// Obtiene el alias único guardado en la cuenta del usuario en `profiles`.
  static Future<String?> fetchAccountAlias() async {
    if (!SupabaseConfig.isConfigured || !SupabaseService.isAuthenticated) {
      return null;
    }
    final uid = SupabaseService.currentUserId;
    if (uid == null) return null;

    try {
      Map<String, dynamic>? res;
      try {
        res = await SupabaseService.client
            .from('profiles')
            .select('alias, avatar_color_index, avatar_icon_index')
            .eq('id', uid)
            .maybeSingle();
      } on PostgrestException catch (e) {
        if (e.code == '42703') {
          res = await SupabaseService.client
              .from('profiles')
              .select('alias')
              .eq('id', uid)
              .maybeSingle();
        } else {
          rethrow;
        }
      }

      final colorIdx = res?['avatar_color_index'];
      final iconIdx = res?['avatar_icon_index'];
      if (colorIdx is int && iconIdx is int) {
        await LocalStorageService.saveAvatar(colorIdx, iconIdx);
      }

      final alias = res?['alias']?.toString().trim();
      if (alias != null && alias.isNotEmpty) {
        await LocalStorageService.saveAlias(alias);
        return alias;
      }
      return null;
    } on PostgrestException catch (e) {
      debugPrint('Aviso consultando alias de cuenta (${e.code}): ${e.message}');
      return null;
    } catch (e) {
      debugPrint('Error consultando alias de cuenta: $e');
      return null;
    }
  }

  /// Valida y reclama un alias único libre para la cuenta actual.
  static Future<String> saveAccountAlias(String rawAlias) async {
    final normalized = AnonymousAliasGenerator.normalizeCustomAlias(rawAlias);
    if (!AnonymousAliasGenerator.isValidCustomAlias(normalized)) {
      throw const AliasException(
        'El alias debe tener entre 2 y 32 caracteres.',
        code: 'invalid_alias',
      );
    }

    var finalAlias = normalized;

    if (SupabaseConfig.isConfigured && SupabaseService.isAuthenticated) {
      final uid = SupabaseService.currentUserId;
      if (uid != null) {
        try {
          final dynamic res = await SupabaseService.client.rpc(
            'claim_unique_alias',
            params: {'p_alias': normalized},
          );
          if (res is Map) {
            if (res['ok'] == true) {
              final claimed = res['alias']?.toString().trim();
              if (claimed != null && claimed.isNotEmpty) {
                finalAlias = claimed;
              }
            } else if (res['code'] == 'alias_taken') {
              throw const AliasException(
                'Ese alias ya está en uso por otra cuenta. Elige uno diferente.',
                code: 'alias_taken',
              );
            } else {
              throw AliasException(
                res['message']?.toString() ?? 'No se pudo guardar el alias.',
                code: res['code']?.toString() ?? 'error',
              );
            }
          }
        } on PostgrestException catch (e) {
          if (e.code == '23505') {
            throw const AliasException(
              'Ese alias ya está en uso por otra cuenta. Elige uno diferente.',
              code: 'alias_taken',
            );
          }
          if (e.code == 'PGRST202' || e.code == '42883') {
            try {
              await SupabaseService.client
                  .from('profiles')
                  .update({'alias': normalized})
                  .eq('id', uid);
            } on PostgrestException catch (e2) {
              if (e2.code == '23505') {
                throw const AliasException(
                  'Ese alias ya está en uso por otra cuenta. Elige uno diferente.',
                  code: 'alias_taken',
                );
              }
              if (e2.code != '42703') {
                throw AliasException(e2.message, code: e2.code ?? 'error');
              }
            }
          } else {
            throw AliasException(e.message, code: e.code ?? 'error');
          }
        }
      }
    }

    await LocalStorageService.saveAlias(finalAlias);
    return finalAlias;
  }

  static Future<void> saveProfile(
    UserProfile profile, {
    bool claimAlias = true,
  }) async {
    final savedAlias = claimAlias
        ? await saveAccountAlias(profile.alias)
        : profile.alias.trim();
    if (SupabaseConfig.isConfigured && SupabaseService.isAuthenticated) {
      final uid = SupabaseService.currentUserId;
      if (uid != null) {
        try {
          await SupabaseService.client
              .from('profiles')
              .update({
                'avatar_color_index': profile.avatarColorIndex,
                'avatar_icon_index': profile.avatarIconIndex,
              })
              .eq('id', uid);
        } on PostgrestException catch (e) {
          if (e.code != '42703') {
            debugPrint(
              'Error guardando avatar en profiles (${e.code}): ${e.message}',
            );
            rethrow;
          }
        }
      }
    }
    await LocalStorageService.saveUserProfile(
      profile.copyWith(alias: savedAlias),
    );
    await CacheService.invalidateAll('forum_posts');
    await CacheService.invalidateAll('student_groups');
    profileRevision.value++;
  }

  /// Verifica si el usuario actual ha aceptado la versión vigente de términos y condiciones.
  static Future<bool> hasAcceptedTerms() async {
    if (!SupabaseConfig.isConfigured) return false;
    final uid = SupabaseService.currentUserId;
    if (uid == null) return false;

    try {
      final res = await SupabaseService.client
          .from('profiles')
          .select('accepted_terms_version')
          .eq('id', uid)
          .maybeSingle();

      if (res == null) return false;
      return res['accepted_terms_version'] == termsVersion;
    } catch (e) {
      debugPrint('Error verificando aceptación de términos: $e');
      return false;
    }
  }

  /// Registra la aceptación de la versión vigente de términos y condiciones.
  static Future<void> acceptTerms() async {
    if (!SupabaseConfig.isConfigured) return;
    final uid = SupabaseService.currentUserId;
    if (uid == null) return;

    try {
      await SupabaseService.client
          .from('profiles')
          .update({
            'accepted_terms_version': termsVersion,
            'accepted_terms_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', uid);
    } catch (e) {
      debugPrint('Error registrando aceptación de términos: $e');
      rethrow;
    }
  }

  /// Devuelve el estado de verificación y hashes del perfil propio, sin exponer datos sensibles.
  static Future<Map<String, dynamic>?> fetchVerificationStatus() async {
    if (!SupabaseConfig.isConfigured) return null;
    final uid = SupabaseService.currentUserId;
    if (uid == null) return null;

    try {
      final res = await SupabaseService.client
          .from('profiles')
          .select('is_verified, verified_at, carne_hash, verification_status, verification_method')
          .eq('id', uid)
          .maybeSingle();

      if (res == null) return null;
      return Map<String, dynamic>.from(res);
    } catch (e) {
      debugPrint('Error al obtener estado de verificación: $e');
      return null;
    }
  }

  /// Reclama credenciales de estudiante mediante la función RPC `claim_student_credentials` (Zero-PII: solo carné).
  static Future<Map<String, dynamic>> claimStudentCredentials(
    String carne,
  ) async {
    if (!SupabaseConfig.isConfigured) {
      return {'ok': false, 'code': 'offline'};
    }
    final uid = SupabaseService.currentUserId;
    if (uid == null || !SupabaseService.isAuthenticated) {
      return {'ok': false, 'code': 'not_authenticated'};
    }
    try {
      final params = <String, dynamic>{
        'p_carne': carne.trim(),
      };
      final dynamic res = await SupabaseService.client.rpc(
        'claim_student_credentials',
        params: params,
      );
      if (res is Map) {
        return Map<String, dynamic>.from(res);
      }
      return {'ok': false, 'code': 'unexpected_response'};
    } catch (e) {
      debugPrint('Error en claimStudentCredentials');
      return {'ok': false, 'code': 'network_error', 'message': e.toString()};
    }
  }

  static Future<List<Post>> fetchUserPosts({
    required String alias,
    String? userId,
  }) async {
    if (!SupabaseConfig.isConfigured) {
      return [];
    }

    int? myColorIndex;
    int? myIconIndex;
    try {
      final profile = await LocalStorageService.getUserProfile();
      myColorIndex = profile.avatarColorIndex;
      myIconIndex = profile.avatarIconIndex;
    } catch (_) {}

    List<Post> mapPosts(List<dynamic> data) {
      return data.map((item) {
        final map = Map<String, dynamic>.from(item);
        final rawCount = map['comments_count'] ?? map['comment_count'];
        final commentCount = (rawCount is int)
            ? rawCount
            : int.tryParse(rawCount?.toString() ?? '0') ?? 0;

        return Post.fromMap(
          map,
          isLikedByMe: false,
          commentCount: commentCount,
        ).copyWith(
          isMine: true,
          avatarColorIndex: myColorIndex,
          avatarIconIndex: myIconIndex,
        );
      }).toList();
    }

    try {
      final response = await SupabaseService.client
          .from('safe_posts_feed')
          .select(_safePostsColumns)
          .eq('is_mine', true)
          .order('created_at', ascending: false)
          .limit(50);
      return mapPosts(response as List<dynamic>);
    } catch (e) {
      if (e is PostgrestException &&
          (e.code == '42501' ||
              e.code == '42703' ||
              e.message.contains('generate_author_hash') ||
              e.code == '42P01')) {
        try {
          final authorsRes = await SupabaseService.client
              .from('post_authors')
              .select('post_id');
          final myPostIds = (authorsRes as List<dynamic>)
              .map((row) => row['post_id']?.toString() ?? '')
              .where((id) => id.isNotEmpty)
              .toList();
          if (myPostIds.isEmpty) return [];

          final response = await SupabaseService.client
              .from('posts')
              .select(_postsFallbackColumns)
              .isFilter('deleted_at', null)
              .neq('moderation_status', 2)
              .inFilter('id', myPostIds)
              .order('created_at', ascending: false)
              .limit(50);
          return mapPosts(response as List<dynamic>);
        } catch (inner) {
          debugPrint('Error en fallback post_authors/posts en perfil: $inner');
        }
      }
      debugPrint('Error al obtener posts del usuario: $e');
      return [];
    }
  }

  static Future<List<WhatsAppGroup>> fetchUserGroups({
    required String alias,
    String? userId,
  }) async {
    if (!SupabaseConfig.isConfigured) {
      return [];
    }

    try {
      final response = await SupabaseService.client
          .from('safe_student_groups')
          .select(_safeStudentGroupsColumns)
          .eq('is_mine', true)
          .order('created_at', ascending: false)
          .limit(50);
      final List<dynamic> data = response as List<dynamic>;
      int? myColorIndex;
      int? myIconIndex;
      try {
        final profile = await LocalStorageService.getUserProfile();
        myColorIndex = profile.avatarColorIndex;
        myIconIndex = profile.avatarIconIndex;
      } catch (_) {}

      return data.map((item) {
        final map = Map<String, dynamic>.from(item);
        return WhatsAppGroup.fromMap(map, isUpvotedByMe: false).copyWith(
          avatarColorIndex: myColorIndex,
          avatarIconIndex: myIconIndex,
        );
      }).toList();
    } catch (e) {
      debugPrint('Error al obtener grupos del usuario: $e');
      return [];
    }
  }

  static Future<List<MarketplaceItem>> fetchUserMarketplaceItems({
    required String alias,
    String? userId,
  }) async {
    if (!SupabaseConfig.isConfigured) {
      return [];
    }

    try {
      final response = await SupabaseService.client
          .from('safe_marketplace_items')
          .select(_safeMarketplaceItemsColumns)
          .eq('is_mine', true)
          .order('created_at', ascending: false)
          .limit(50);
      final List<dynamic> data = response as List<dynamic>;

      return data.map((item) {
        final map = Map<String, dynamic>.from(item);
        return MarketplaceItem.fromMap(map, isUpvotedByMe: false);
      }).toList();
    } catch (e) {
      debugPrint(
        'Error al obtener publicaciones de marketplace del usuario: $e',
      );
      return [];
    }
  }

  /// Soft delete de post respetando retención legal y limpiando medios en R2.
  static Future<bool> deletePost(String postId) async {
    if (!SupabaseConfig.isConfigured) return true;
    try {
      Map<String, dynamic>? check;
      try {
        check = await SupabaseService.client
            .from('posts')
            .select('is_legal_hold, image_url, video_url')
            .eq('id', postId)
            .maybeSingle();
      } on PostgrestException catch (e) {
        if (e.code == '42703') {
          check = await SupabaseService.client
              .from('posts')
              .select('is_legal_hold, image_url')
              .eq('id', postId)
              .maybeSingle();
        } else {
          rethrow;
        }
      }

      if (check != null && check['is_legal_hold'] == true) {
        debugPrint('Post $postId bajo retención legal; borrado rechazado.');
        return false;
      }

      await SupabaseService.client
          .from('posts')
          .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', postId);
      await StorageService.deleteMediaUrls([
        check?['image_url']?.toString(),
        check?['video_url']?.toString(),
      ]);
      await CacheService.invalidateAll('forum_posts');
      return true;
    } on PostgrestException catch (e) {
      debugPrint('Error Postgrest al eliminar post: $e');
      return false;
    } catch (e) {
      debugPrint('Error al eliminar post: $e');
      return false;
    }
  }

  /// Soft delete de grupo estudiantil respetando retención legal y limpiando medios en R2.
  static Future<bool> deleteGroup(String groupId) async {
    if (!SupabaseConfig.isConfigured) return true;
    try {
      final check = await SupabaseService.client
          .from('student_groups')
          .select('is_legal_hold, image_url')
          .eq('id', groupId)
          .maybeSingle();

      if (check != null && check['is_legal_hold'] == true) {
        debugPrint('Grupo $groupId bajo retención legal; borrado rechazado.');
        return false;
      }

      await SupabaseService.client
          .from('student_groups')
          .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', groupId);
      await StorageService.deleteMediaUrl(check?['image_url']?.toString());
      await CacheService.invalidateAll('student_groups');
      return true;
    } on PostgrestException catch (e) {
      debugPrint('Error Postgrest al eliminar grupo: $e');
      return false;
    } catch (e) {
      debugPrint('Error al eliminar grupo: $e');
      return false;
    }
  }

  /// Soft delete de artículo de marketplace respetando retención legal y limpiando medios en R2.
  static Future<bool> deleteMarketplaceItem(String itemId) async {
    if (!SupabaseConfig.isConfigured) return true;
    try {
      Map<String, dynamic>? check;
      try {
        check = await SupabaseService.client
            .from('marketplace_items')
            .select('is_legal_hold, image_urls, video_url')
            .eq('id', itemId)
            .maybeSingle();
      } on PostgrestException catch (e) {
        if (e.code == '42703') {
          check = await SupabaseService.client
              .from('marketplace_items')
              .select('is_legal_hold, image_urls')
              .eq('id', itemId)
              .maybeSingle();
        } else {
          rethrow;
        }
      }

      if (check != null && check['is_legal_hold'] == true) {
        debugPrint('Artículo $itemId bajo retención legal; borrado rechazado.');
        return false;
      }

      await SupabaseService.client
          .from('marketplace_items')
          .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', itemId);

      final rawUrls = check?['image_urls'];
      final mediaUrls = <String?>[
        if (rawUrls is List) ...rawUrls.map((u) => u?.toString()),
        check?['video_url']?.toString(),
      ];
      await StorageService.deleteMediaUrls(mediaUrls);
      return true;
    } on PostgrestException catch (e) {
      debugPrint('Error Postgrest al eliminar anuncio de marketplace: $e');
      return false;
    } catch (e) {
      debugPrint('Error al eliminar anuncio de marketplace: $e');
      return false;
    }
  }
}
