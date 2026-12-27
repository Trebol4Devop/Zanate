import 'dart:math';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../features/forum/models/discord_forum_models.dart';
import '../config/supabase_config.dart';
import '../constants/anonymous_aliases.dart';
import '../constants/categories.dart';
import '../models/post.dart';
import '../utils/input_sanitizer.dart';
import 'cache_service.dart';
import 'local_storage_service.dart';
import 'publish_cooldown_service.dart';
import 'storage_service.dart';
import 'supabase_service.dart';

enum FeedMode { organic, hot, recent }

class LegalHoldException implements Exception {
  final String message;
  const LegalHoldException([
    this.message =
        'Este contenido está bajo retención legal y no puede eliminarse.',
  ]);

  @override
  String toString() => 'LegalHoldException: $message';
}

class ForumService {
  static const String _cacheNamespace = 'forum_posts';
  static int _rotationTick = 0;

  /// Mezcla rotativamente publicaciones más interactuadas y más recientes
  /// para evitar mostrar siempre el mismo orden estático mientras se diseña
  /// el algoritmo orgánico definitivo. Los posts fijados se mantienen arriba.
  static List<Post> blendOrganicFeed(List<Post> posts, {int? rotationSeed}) {
    if (posts.length <= 2) return List<Post>.from(posts);

    final pinned = posts.where((p) => p.isPinned).toList();
    final regular = posts.where((p) => !p.isPinned).toList();
    if (regular.length <= 2) return [...pinned, ...regular];

    final seed = rotationSeed ??
        ((DateTime.now().millisecondsSinceEpoch ~/ (1000 * 60 * 5)) +
            (++_rotationTick));

    double interactionScore(Post p) {
      return p.hotScore +
          p.likes * 1.5 +
          p.commentsCount * 2.5 +
          p.repostsCount * 2.0 +
          p.sharesCount * 1.0;
    }

    final hotPool = List<Post>.from(regular)
      ..sort((a, b) {
        final cmp = interactionScore(b).compareTo(interactionScore(a));
        if (cmp != 0) return cmp;
        return b.createdAt.compareTo(a.createdAt);
      });

    final recentPool = List<Post>.from(regular)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    // Rotación suave por bloques pequeños (ventana de 4) para variar el feed
    // sin enterrar contenido relevante o recién publicado.
    List<Post> rotateBuckets(List<Post> source, int bucketSeed) {
      final rng = Random(bucketSeed);
      final out = <Post>[];
      const bucketSize = 4;
      for (int i = 0; i < source.length; i += bucketSize) {
        final end = (i + bucketSize < source.length)
            ? i + bucketSize
            : source.length;
        final chunk = source.sublist(i, end);
        if (chunk.length > 1) {
          final shift = rng.nextInt(chunk.length);
          out.addAll(chunk.sublist(shift));
          out.addAll(chunk.sublist(0, shift));
        } else {
          out.addAll(chunk);
        }
      }
      return out;
    }

    final rotatedHot = rotateBuckets(hotPool, seed * 31 + 7);
    final rotatedRecent = rotateBuckets(recentPool, seed * 17 + 13);

    final result = <Post>[...pinned];
    final seenIds = <String>{for (final p in pinned) p.id};
    int hi = 0;
    int ri = 0;
    bool pickHotNext = seed.isEven;

    while (hi < rotatedHot.length || ri < rotatedRecent.length) {
      final primary = pickHotNext ? rotatedHot : rotatedRecent;
      final secondary = pickHotNext ? rotatedRecent : rotatedHot;

      Post? next;
      if (pickHotNext) {
        while (hi < primary.length && seenIds.contains(primary[hi].id)) {
          hi++;
        }
        if (hi < primary.length) {
          next = primary[hi++];
        }
      } else {
        while (ri < primary.length && seenIds.contains(primary[ri].id)) {
          ri++;
        }
        if (ri < primary.length) {
          next = primary[ri++];
        }
      }

      if (next == null) {
        if (pickHotNext) {
          while (ri < secondary.length && seenIds.contains(secondary[ri].id)) {
            ri++;
          }
          if (ri < secondary.length) next = secondary[ri++];
        } else {
          while (hi < secondary.length && seenIds.contains(secondary[hi].id)) {
            hi++;
          }
          if (hi < secondary.length) next = secondary[hi++];
        }
      }

      if (next == null) break;
      seenIds.add(next.id);
      result.add(next);
      pickHotNext = !pickHotNext;
    }

    return result;
  }

  static const String _postFallbackColumns =
      'id, title, category, content, author_alias, author_hash, likes, carrera, forum_server_id, image_url, gif_url, video_url, is_pinned, quoted_post_id, reposts_count, shares_count, moderation_status, created_at, comments_count, hot_score, expires_at, deleted_at, is_legal_hold';

  static const String _commentFallbackColumns =
      'id, post_id, parent_id, content, author_alias, author_hash, gif_url, created_at, moderation_status, is_op, likes_count, deleted_at';

  static Set<String> _getCareerIdsForFaculty(
    String facultadId, {
    List<ForumFaculty>? faculties,
  }) {
    if (facultadId == 'todas') return <String>{'todas'};
    final careerIds = <String>{};
    if (faculties != null) {
      final loadedFac = faculties.cast<ForumFaculty?>().firstWhere(
        (f) => f?.id == facultadId,
        orElse: () => null,
      );
      if (loadedFac != null) {
        for (final c in loadedFac.careers) {
          if (c.id != 'todas' && c.id.isNotEmpty) {
            careerIds.add(c.id);
          }
        }
      }
    }
    final fac = USACConstants.facultades.firstWhere(
      (f) => f['id'] == facultadId,
      orElse: () => <String, dynamic>{},
    );
    final rawCarreras = fac['carreras'] as List<dynamic>? ?? [];
    for (final c in rawCarreras) {
      final cid = c['id']?.toString();
      if (cid != null && cid.isNotEmpty && cid != 'todas') {
        careerIds.add(cid);
      }
    }
    final defaultFac = ForumFaculty.findByFacultadId(facultadId);
    if (defaultFac != null) {
      for (final c in defaultFac.careers) {
        if (c.id != 'todas') {
          careerIds.add(c.id);
        }
      }
    }
    if (facultadId == '08') {
      careerIds.add('area_comun');
    }
    return careerIds;
  }

  static Future<List<Post>> fetchPosts({
    String category = 'todos',
    String facultad = 'todas',
    String carrera = 'todas',
    String? forumServerId,
    String? serverKind,
    List<String>? childServerIds,
    String searchQuery = '',
    bool showOnlyBookmarks = false,
    FeedMode feedMode = FeedMode.organic,
    bool forceRefresh = false,
    List<ForumFaculty>? faculties,
  }) async {
    final effectiveServerId = (forumServerId ?? '').trim();
    final cacheKey = CacheService.buildKey({
      'user': SupabaseService.currentUserId ?? 'anon',
      'category': category,
      'facultad': facultad,
      'carrera': carrera,
      'server': effectiveServerId,
      'serverKind': serverKind ?? '',
      'search': searchQuery.trim().toLowerCase(),
      'bookmarks': showOnlyBookmarks,
      'feedMode': feedMode.name,
    });

    final cached = forceRefresh
        ? null
        : CacheService.get<List<Post>>(_cacheNamespace, cacheKey);
    if (cached != null) return List<Post>.from(cached);

    if (!SupabaseConfig.isConfigured) {
      throw Exception('La aplicación no está conectada a la base de datos.');
    }

    try {
      final currentUserId = SupabaseService.currentUserId;

      PostgrestFilterBuilder<List<Map<String, dynamic>>> applyScopeFilter(
        PostgrestFilterBuilder<List<Map<String, dynamic>>> q,
      ) {
        if (effectiveServerId == 'general' || carrera == 'general') {
          return q.or('forum_server_id.eq.general,carrera.in.(general,todas)');
        }
        if (serverKind == 'faculty' && effectiveServerId.isNotEmpty) {
          final serverIds = <String>{
            effectiveServerId,
            ...?childServerIds,
          }.where((id) => id.isNotEmpty).toList();
          final careerIds = _getCareerIdsForFaculty(
            facultad,
            faculties: faculties,
          );
          final parts = <String>[];
          if (serverIds.isNotEmpty) {
            parts.add('forum_server_id.in.(${serverIds.join(',')})');
          }
          if (careerIds.isNotEmpty) {
            parts.add('carrera.in.(${careerIds.join(',')})');
          }
          if (parts.isNotEmpty) {
            return q.or(parts.join(','));
          }
        }
        if (effectiveServerId.isNotEmpty && effectiveServerId != 'todas') {
          if (carrera.isNotEmpty && carrera != 'todas' && carrera != effectiveServerId) {
            return q.or(
              'forum_server_id.eq.$effectiveServerId,carrera.eq.$carrera',
            );
          }
          return q.or(
            'forum_server_id.eq.$effectiveServerId,carrera.eq.$effectiveServerId',
          );
        }
        if (carrera != 'todas') {
          return q.eq('carrera', carrera);
        }
        if (facultad != 'todas') {
          final careerIds = _getCareerIdsForFaculty(
            facultad,
            faculties: faculties,
          );
          return q.inFilter(
            'carrera',
            careerIds.isNotEmpty ? careerIds.toList() : const ['__none__'],
          );
        }
        return q;
      }

      if (showOnlyBookmarks) {
        if (currentUserId == null) return [];
        final bookmarksRes = await SupabaseService.client
            .from('post_bookmarks')
            .select('post_id')
            .eq('user_id', currentUserId)
            .order('created_at', ascending: false)
            .timeout(const Duration(seconds: 10));
        final bookmarkedIds = (bookmarksRes as List<dynamic>)
            .map((e) => e['post_id'].toString())
            .toList();
        if (bookmarkedIds.isEmpty) return [];

        var bookmarksQuery = applyScopeFilter(
          SupabaseService.client
              .from('posts')
              .select(_postFallbackColumns)
              .isFilter('deleted_at', null)
              .neq('moderation_status', 2)
              .inFilter('id', bookmarkedIds),
        );

        if (searchQuery.trim().isNotEmpty) {
          final q = InputSanitizer.sanitizePostgrestSearch(searchQuery);
          if (q.isNotEmpty) {
            bookmarksQuery = bookmarksQuery.or(
              'title.ilike.%$q%,content.ilike.%$q%',
            );
          }
        }

        final PostgrestTransformBuilder<List<Map<String, dynamic>>>
        orderedBookmarksQuery;
        if (feedMode == FeedMode.hot) {
          orderedBookmarksQuery = bookmarksQuery
              .order('is_pinned', ascending: false)
              .order('hot_score', ascending: false)
              .order('created_at', ascending: false);
        } else {
          orderedBookmarksQuery = bookmarksQuery
              .order('is_pinned', ascending: false)
              .order('created_at', ascending: false);
        }

        final postsRes = await orderedBookmarksQuery.timeout(
          const Duration(seconds: 10),
        );
        final List<dynamic> data = postsRes as List<dynamic>;
        final posts = await _hydratePosts(data, currentUserId);
        CacheService.set(_cacheNamespace, cacheKey, List<Post>.from(posts));
        return posts;
      }

      var query = applyScopeFilter(
        SupabaseService.client
            .from('posts')
            .select(_postFallbackColumns)
            .isFilter('deleted_at', null)
            .neq('moderation_status', 2),
      );

      if (category != 'todos') {
        query = query.eq('category', category);
      }

      if (searchQuery.trim().isNotEmpty) {
        final q = InputSanitizer.sanitizePostgrestSearch(searchQuery);
        if (q.isNotEmpty) {
          query = query.or('title.ilike.%$q%,content.ilike.%$q%');
        }
      } else {
        final nowIso = DateTime.now().toUtc().toIso8601String();
        query = query.or('expires_at.is.null,expires_at.gt.$nowIso');
      }

      final PostgrestTransformBuilder<List<Map<String, dynamic>>> orderedQuery;
      if (feedMode == FeedMode.hot) {
        orderedQuery = query
            .order('is_pinned', ascending: false)
            .order('hot_score', ascending: false)
            .order('created_at', ascending: false);
      } else {
        orderedQuery = query
            .order('is_pinned', ascending: false)
            .order('created_at', ascending: false);
      }

      final response = await orderedQuery
          .limit(50)
          .timeout(const Duration(seconds: 10));
      final List<dynamic> data = response as List<dynamic>;
      final hydrated = await _hydratePosts(data, currentUserId);
      final posts = (feedMode == FeedMode.organic && searchQuery.trim().isEmpty)
          ? blendOrganicFeed(hydrated)
          : hydrated;

      CacheService.set(_cacheNamespace, cacheKey, List<Post>.from(posts));
      return posts;
    } catch (e) {
      debugPrint('Error al obtener posts del foro: $e');
      rethrow;
    }
  }

  static Future<List<Post>> _hydratePosts(
    List<dynamic> data,
    String? currentUserId,
  ) async {
    if (data.isEmpty) return [];

    final postIds = data.map((item) => item['id'].toString()).toList();
    final Set<String> likedPostIds = {};
    final Set<String> bookmarkedPostIds = {};
    final Set<String> myPostIds = {};
    final Map<String, String> userVotesByPollId = {};
    final Map<String, PostPoll> pollsByPostId = {};
    final Map<String, Post> quotedPostsMap = {};

    // 1. Liked and Bookmarked sets y autoría de posts (sin proyectar user_id)
    if (currentUserId != null) {
      try {
        final likesRes = await SupabaseService.client
            .from('post_likes')
            .select('post_id')
            .eq('user_id', currentUserId)
            .inFilter('post_id', postIds);

        for (var item in likesRes) {
          likedPostIds.add(item['post_id'].toString());
        }
      } catch (e) {
        debugPrint('Error cargando likes del usuario: $e');
      }

      try {
        final bookmarksRes = await SupabaseService.client
            .from('post_bookmarks')
            .select('post_id')
            .eq('user_id', currentUserId)
            .inFilter('post_id', postIds);

        for (var item in bookmarksRes) {
          bookmarkedPostIds.add(item['post_id'].toString());
        }
      } catch (e) {
        debugPrint('Error cargando marcadores del usuario: $e');
      }

      try {
        final authorsRes = await SupabaseService.client
            .from('post_authors')
            .select('post_id')
            .inFilter('post_id', postIds);

        for (var item in authorsRes) {
          myPostIds.add(item['post_id'].toString());
        }
      } catch (e) {
        debugPrint('Error verificando autoría de posts: $e');
      }
    }

    final commentsCountByPostId = <String, int>{};
    if (postIds.isNotEmpty) {
      try {
        final commentsRes = await SupabaseService.client
            .from('comments')
            .select('post_id')
            .inFilter('post_id', postIds)
            .isFilter('deleted_at', null)
            .neq('moderation_status', 2);

        for (final item in commentsRes) {
          final pid = item['post_id']?.toString();
          if (pid != null) {
            commentsCountByPostId[pid] =
                (commentsCountByPostId[pid] ?? 0) + 1;
          }
        }
      } catch (e) {
        debugPrint('Aviso contando comentarios de posts: $e');
      }
    }

    // 2. Polls for posts
    try {
      final pollsRes = await SupabaseService.client
          .from('post_polls')
          .select(
            'id, post_id, question, created_at, post_poll_options(id, poll_id, option_text, votes_count)',
          )
          .inFilter('post_id', postIds);

      final pollIds = (pollsRes as List<dynamic>)
          .map((p) => p['id'].toString())
          .toList();

      if (currentUserId != null && pollIds.isNotEmpty) {
        try {
          final votesRes = await SupabaseService.client
              .from('post_poll_votes')
              .select('poll_id, option_id')
              .eq('user_id', currentUserId)
              .inFilter('poll_id', pollIds);

          for (var v in votesRes) {
            userVotesByPollId[v['poll_id'].toString()] = v['option_id']
                .toString();
          }
        } catch (e) {
          debugPrint('Error cargando votos de encuestas: $e');
        }
      }

      for (var p in pollsRes) {
        final pollId = p['id'].toString();
        final postId = p['post_id'].toString();
        final rawOptions = p['post_poll_options'] as List<dynamic>? ?? [];
        final options = rawOptions
            .map((o) => PollOption.fromMap(Map<String, dynamic>.from(o)))
            .toList();
        // Sort options deterministically
        options.sort((a, b) => a.id.compareTo(b.id));

        pollsByPostId[postId] = PostPoll(
          id: pollId,
          postId: postId,
          question: p['question'] ?? '',
          options: options,
          myVotedOptionId: userVotesByPollId[pollId],
        );
      }
    } catch (e) {
      debugPrint('Error cargando encuestas: $e');
    }

    // 3. Posts citados
    final quotedIds = data
        .map((item) => item['quoted_post_id']?.toString())
        .where((id) => id != null && id.isNotEmpty)
        .cast<String>()
        .toSet()
        .toList();

    if (quotedIds.isNotEmpty) {
      try {
        final quotedRes = await SupabaseService.client
            .from('posts')
            .select(_postFallbackColumns)
            .isFilter('deleted_at', null)
            .neq('moderation_status', 2)
            .inFilter('id', quotedIds);

        for (var q in quotedRes) {
          final qPost = Post.fromMap(Map<String, dynamic>.from(q));
          quotedPostsMap[qPost.id] = qPost;
        }
      } catch (e) {
        debugPrint('Error cargando posts citados: $e');
      }
    }

    // 4. Avatares y alias vivos desde Supabase (sin exponer user_id)
    final Map<String, ({int? color, int? icon, String? alias})> liveProfilesByPostId = {};
    final allPostIds = <String>{...postIds, ...quotedIds}.toList();
    if (allPostIds.isNotEmpty) {
      try {
        final avatarsRes = await SupabaseService.client.rpc(
          'get_posts_avatars',
          params: {'p_post_ids': allPostIds},
        );
        if (avatarsRes is List) {
          for (final item in avatarsRes) {
            if (item is! Map) continue;
            final pid = item['post_id']?.toString();
            final colorIdx = item['avatar_color_index'] is int
                ? item['avatar_color_index'] as int
                : int.tryParse(item['avatar_color_index']?.toString() ?? '');
            final iconIdx = item['avatar_icon_index'] is int
                ? item['avatar_icon_index'] as int
                : int.tryParse(item['avatar_icon_index']?.toString() ?? '');
            final rawAlias = item['author_alias']?.toString().trim();
            final alias = (rawAlias != null && rawAlias.isNotEmpty) ? rawAlias : null;
            if (pid != null && (colorIdx != null || iconIdx != null || alias != null)) {
              liveProfilesByPostId[pid] = (color: colorIdx, icon: iconIdx, alias: alias);
            }
          }
        }
      } catch (e) {
        debugPrint('Aviso cargando avatares/alias de posts: $e');
      }
    }

    if (liveProfilesByPostId.isNotEmpty && quotedPostsMap.isNotEmpty) {
      for (final entry in quotedPostsMap.entries.toList()) {
        final lp = liveProfilesByPostId[entry.key];
        if (lp != null) {
          quotedPostsMap[entry.key] = entry.value.copyWith(
            authorAlias: lp.alias,
            avatarColorIndex: lp.color,
            avatarIconIndex: lp.icon,
          );
        }
      }
    }

    int? myColorIndex;
    int? myIconIndex;
    String? myAlias;
    final hasMinePost =
        myPostIds.isNotEmpty ||
        data.any(
          (item) =>
              item is Map &&
              (item['is_mine'] == true || item['is_my_post'] == true),
        );
    if (hasMinePost) {
      try {
        final profile = await LocalStorageService.getUserProfile();
        myColorIndex = profile.avatarColorIndex;
        myIconIndex = profile.avatarIconIndex;
        if (profile.alias.trim().isNotEmpty) {
          myAlias = profile.alias.trim();
        }
      } catch (_) {}
    }

    final nowUtc = DateTime.now().toUtc();
    return data
        .map((item) {
          final map = Map<String, dynamic>.from(item);
          final postId = map['id'].toString();
          int? commentCount = commentsCountByPostId[postId];
          if (commentCount == null &&
              map['comments'] is List &&
              (map['comments'] as List).isNotEmpty) {
            final countObj = (map['comments'] as List).first;
            final raw = countObj['count'];
            if (raw is int) commentCount = raw;
          }

          final qId = map['quoted_post_id']?.toString();
          final quoted = (qId != null) ? quotedPostsMap[qId] : null;

          final bool isMine =
              map['is_mine'] == true ||
              map['is_my_post'] == true ||
              myPostIds.contains(postId);
          map['is_mine'] = isMine;

          final lp = liveProfilesByPostId[postId];

          return Post.fromMap(
            map,
            isLikedByMe: likedPostIds.contains(postId),
            isBookmarkedByMe: bookmarkedPostIds.contains(postId),
            commentCount: commentCount,
            poll: pollsByPostId[postId],
            quotedPost: quoted,
          ).copyWith(
            isMine: isMine,
            commentsCount: commentCount,
            authorAlias: lp?.alias ?? (isMine ? myAlias : null),
            avatarColorIndex: lp?.color ?? (isMine ? myColorIndex : null),
            avatarIconIndex: lp?.icon ?? (isMine ? myIconIndex : null),
          );
        })
        .where(
          (p) => p.expiresAt == null || p.expiresAt!.toUtc().isAfter(nowUtc),
        )
        .toList();
  }

  static Future<bool> toggleLike(Post post) async {
    if (!SupabaseConfig.isConfigured) {
      throw Exception('La aplicación no está conectada a la base de datos.');
    }
    final currentUserId = SupabaseService.currentUserId;
    if (currentUserId == null) return post.isLikedByMe;

    try {
      if (post.isLikedByMe) {
        await SupabaseService.client
            .from('post_likes')
            .delete()
            .eq('post_id', post.id)
            .eq('user_id', currentUserId);
        await CacheService.invalidateAll(_cacheNamespace);
        return false;
      } else {
        await SupabaseService.client.from('post_likes').insert({
          'post_id': post.id,
          'user_id': currentUserId,
        });
        await CacheService.invalidateAll(_cacheNamespace);
        return true;
      }
    } catch (e) {
      debugPrint('Error al procesar like: $e');
      return post.isLikedByMe;
    }
  }

  static Future<bool> toggleBookmark(Post post) async {
    if (!SupabaseConfig.isConfigured) {
      throw Exception('La aplicación no está conectada a la base de datos.');
    }
    final currentUserId = SupabaseService.currentUserId;
    if (currentUserId == null) return post.isBookmarkedByMe;

    try {
      if (post.isBookmarkedByMe) {
        await SupabaseService.client
            .from('post_bookmarks')
            .delete()
            .eq('post_id', post.id)
            .eq('user_id', currentUserId);
        await CacheService.invalidateAll(_cacheNamespace);
        return false;
      } else {
        await SupabaseService.client.from('post_bookmarks').insert({
          'post_id': post.id,
          'user_id': currentUserId,
        });
        await CacheService.invalidateAll(_cacheNamespace);
        return true;
      }
    } catch (e) {
      debugPrint('Error al procesar marcador guardado: $e');
      return post.isBookmarkedByMe;
    }
  }

  static Future<bool> votePoll({
    required String pollId,
    required String optionId,
  }) async {
    if (!SupabaseConfig.isConfigured) {
      throw Exception('La aplicación no está conectada a la base de datos.');
    }
    final currentUserId = SupabaseService.currentUserId;
    if (currentUserId == null) return false;

    try {
      await SupabaseService.client
          .from('post_poll_votes')
          .delete()
          .eq('poll_id', pollId)
          .eq('user_id', currentUserId);

      await SupabaseService.client.from('post_poll_votes').insert({
        'poll_id': pollId,
        'option_id': optionId,
        'user_id': currentUserId,
      });

      await CacheService.invalidateAll(_cacheNamespace);
      return true;
    } catch (e) {
      debugPrint('Error al votar en encuesta: $e');
      return false;
    }
  }

  static Future<Post?> createPost({
    required String title,
    required String content,
    required String category,
    required String carrera,
    String? forumServerId,
    required String authorAlias,
    String? imageUrl,
    String? gifUrl,
    String? videoUrl,
    String? quotedPostId,
    String? pollQuestion,
    List<String>? pollOptions,
    bool ephemeral = false,
    DateTime? expiresAt,
  }) async {
    if (!SupabaseConfig.isConfigured) {
      throw Exception('La aplicación no está conectada a la base de datos.');
    }

    final userId = SupabaseService.currentUserId;
    if (userId == null) {
      throw Exception(
        'Debes iniciar sesión para publicar en el foro estudiantil.',
      );
    }

    final cooldownRemaining = await PublishCooldownService.remainingCooldown(
      'post',
    );
    if (cooldownRemaining != null) {
      throw Exception(
        PublishCooldownService.formatCooldownMessage(cooldownRemaining),
      );
    }

    try {
      DateTime? effectiveExpiresAt = expiresAt;
      if (effectiveExpiresAt == null && ephemeral) {
        effectiveExpiresAt = DateTime.now().toUtc().add(
          const Duration(hours: 24),
        );
      }

      final postMap = {
        'title': title.trim(),
        'content': content.trim(),
        'category': category,
        'carrera': carrera,
        if (forumServerId != null && forumServerId.isNotEmpty)
          'forum_server_id': forumServerId,
        'author_alias': AnonymousAliasGenerator.ensureValidForBackend(
          authorAlias,
        ),
        'user_id': userId,
        'image_url': imageUrl?.trim().isEmpty == true ? null : imageUrl?.trim(),
        'gif_url': gifUrl?.trim().isEmpty == true ? null : gifUrl?.trim(),
        if (videoUrl != null && videoUrl.trim().isNotEmpty)
          'video_url': videoUrl.trim(),
        'quoted_post_id': quotedPostId,
        'likes': 0,
        'reposts_count': 0,
        'moderation_status': 0,
        if (effectiveExpiresAt != null)
          'expires_at': effectiveExpiresAt.toUtc().toIso8601String(),
      };

      const selectColumns =
          'id, title, category, content, author_alias, author_hash, likes, carrera, forum_server_id, image_url, gif_url, is_pinned, quoted_post_id, reposts_count, shares_count, moderation_status, created_at, comments_count, hot_score, expires_at, deleted_at, is_legal_hold';
      final selectWithVideo = '$selectColumns, video_url';

      Map<String, dynamic> res;
      if (videoUrl != null && videoUrl.trim().isNotEmpty) {
        res = await SupabaseService.client
            .from('posts')
            .insert(postMap)
            .select(selectWithVideo)
            .single();
      } else {
        try {
          res = await SupabaseService.client
              .from('posts')
              .insert(postMap)
              .select(selectWithVideo)
              .single();
        } on PostgrestException catch (e) {
          if (e.code == '42703' || e.message.contains('video_url')) {
            res = await SupabaseService.client
                .from('posts')
                .insert(postMap)
                .select(selectColumns)
                .single();
          } else {
            rethrow;
          }
        }
      }

      final profile = await LocalStorageService.getUserProfile();
      final createdPost = Post.fromMap(Map<String, dynamic>.from(res)).copyWith(
        isMine: true,
        avatarColorIndex: profile.avatarColorIndex,
        avatarIconIndex: profile.avatarIconIndex,
      );

      // Create poll if provided
      if (pollQuestion != null &&
          pollQuestion.trim().isNotEmpty &&
          pollOptions != null &&
          pollOptions.length >= 2) {
        final pollRes = await SupabaseService.client
            .from('post_polls')
            .insert({
              'post_id': createdPost.id,
              'question': pollQuestion.trim(),
            })
            .select('id')
            .single();

        final pollId = pollRes['id'].toString();
        final optionsInserts = pollOptions
            .where((opt) => opt.trim().isNotEmpty)
            .map((opt) => {'poll_id': pollId, 'option_text': opt.trim()})
            .toList();

        if (optionsInserts.isNotEmpty) {
          await SupabaseService.client
              .from('post_poll_options')
              .insert(optionsInserts);
        }
      }

      await PublishCooldownService.recordPublish('post');
      await CacheService.invalidateAll(_cacheNamespace);
      return createdPost;
    } catch (e) {
      debugPrint('Error al crear post: $e');
      rethrow;
    }
  }

  static Future<List<PostComment>> fetchCommentsTree(String postId) async {
    if (!SupabaseConfig.isConfigured) {
      throw Exception('La aplicación no está conectada a la base de datos.');
    }

    try {
      final response = await SupabaseService.client
          .from('comments')
          .select(_commentFallbackColumns)
          .isFilter('deleted_at', null)
          .neq('moderation_status', 2)
          .eq('post_id', postId)
          .order('created_at', ascending: true)
          .timeout(const Duration(seconds: 10));

      final List<dynamic> data = response as List<dynamic>;
      final List<PostComment> allComments = data
          .map((item) => PostComment.fromMap(Map<String, dynamic>.from(item)))
          .toList();

      final currentUserId = SupabaseService.currentUserId;
      final Set<String> myCommentIds = {};
      final Map<String, ({int? color, int? icon, String? alias})> liveProfilesByCommentId = {};
      if (allComments.isNotEmpty) {
        final commentIds = allComments.map((c) => c.id).toList();
        if (currentUserId != null) {
          try {
            final authorsRes = await SupabaseService.client
                .from('comment_authors')
                .select('comment_id')
                .inFilter('comment_id', commentIds);
            for (var item in authorsRes) {
              myCommentIds.add(item['comment_id'].toString());
            }
          } catch (e) {
            debugPrint('Error verificando autoría de comentarios: $e');
          }
        }

        try {
          final avatarsRes = await SupabaseService.client.rpc(
            'get_comments_avatars',
            params: {'p_comment_ids': commentIds},
          );
          if (avatarsRes is List) {
            for (final item in avatarsRes) {
              if (item is! Map) continue;
              final cid = item['comment_id']?.toString();
              final colorIdx = item['avatar_color_index'] is int
                  ? item['avatar_color_index'] as int
                  : int.tryParse(item['avatar_color_index']?.toString() ?? '');
              final iconIdx = item['avatar_icon_index'] is int
                  ? item['avatar_icon_index'] as int
                  : int.tryParse(item['avatar_icon_index']?.toString() ?? '');
              final rawAlias = item['author_alias']?.toString().trim();
              final alias = (rawAlias != null && rawAlias.isNotEmpty) ? rawAlias : null;
              if (cid != null && (colorIdx != null || iconIdx != null || alias != null)) {
                liveProfilesByCommentId[cid] = (color: colorIdx, icon: iconIdx, alias: alias);
              }
            }
          }
        } catch (e) {
          debugPrint('Aviso cargando avatares/alias de comentarios: $e');
        }
      }

      final Map<String, PostComment> map = {};
      final List<PostComment> rootComments = [];

      int? myCommentColorIndex;
      int? myCommentIconIndex;
      String? myCommentAlias;
      final hasMineComment =
          myCommentIds.isNotEmpty || allComments.any((c) => c.isMine);
      if (hasMineComment) {
        try {
          final profile = await LocalStorageService.getUserProfile();
          myCommentColorIndex = profile.avatarColorIndex;
          myCommentIconIndex = profile.avatarIconIndex;
          if (profile.alias.trim().isNotEmpty) {
            myCommentAlias = profile.alias.trim();
          }
        } catch (_) {}
      }

      for (var i = 0; i < allComments.length; i++) {
        var c = allComments[i];
        c.children = [];
        final isMine = myCommentIds.contains(c.id) ? true : c.isMine;
        final lp = liveProfilesByCommentId[c.id];
        if (isMine || lp != null) {
          c = c.copyWith(
            isMine: isMine,
            authorAlias: lp?.alias ?? (isMine ? myCommentAlias : null) ?? c.authorAlias,
            avatarColorIndex:
                lp?.color ?? (isMine ? myCommentColorIndex : null) ?? c.avatarColorIndex,
            avatarIconIndex:
                lp?.icon ?? (isMine ? myCommentIconIndex : null) ?? c.avatarIconIndex,
          );
          allComments[i] = c;
        }
        map[c.id] = c;
      }

      bool hasCycle(String currentId, String targetParentId) {
        String? next = targetParentId;
        int hops = 0;
        final Set<String> visited = {currentId};
        while (next != null && hops < 15) {
          if (visited.contains(next)) return true;
          visited.add(next);
          next = map[next]?.parentId;
          hops++;
        }
        return false;
      }

      for (var c in allComments) {
        final pId = c.parentId;
        if (pId != null &&
            pId.trim().isNotEmpty &&
            map.containsKey(pId) &&
            pId != c.id &&
            !hasCycle(c.id, pId)) {
          map[pId]!.children.add(c);
        } else {
          rootComments.add(c);
        }
      }

      return rootComments;
    } catch (e) {
      if (e is PostgrestException &&
          (e.code == '42501' ||
              e.message.contains('generate_author_hash') ||
              e.code == '42P01')) {
        try {
          final fallbackRes = await SupabaseService.client
              .from('comments')
              .select(_commentFallbackColumns)
              .eq('post_id', postId)
              .isFilter('deleted_at', null)
              .neq('moderation_status', 2)
              .order('created_at', ascending: true)
              .timeout(const Duration(seconds: 10));
          final List<dynamic> data = fallbackRes as List<dynamic>;
          final List<PostComment> allComments = data
              .map(
                (item) => PostComment.fromMap(Map<String, dynamic>.from(item)),
              )
              .toList();
          for (var c in allComments) {
            c.children = [];
          }
          final Map<String, PostComment> map = {};
          final List<PostComment> rootComments = [];
          for (var c in allComments) {
            map[c.id] = c;
          }
          for (var c in allComments) {
            final pId = c.parentId;
            if (pId != null &&
                pId.trim().isNotEmpty &&
                map.containsKey(pId) &&
                pId != c.id) {
              map[pId]!.children.add(c);
            } else {
              rootComments.add(c);
            }
          }
          return rootComments;
        } catch (inner) {
          debugPrint('Error en fallback directo a tabla comments: $inner');
        }
      }
      debugPrint('Error al obtener comentarios: $e');
      rethrow;
    }
  }

  static Future<PostComment?> addComment({
    required String postId,
    required String content,
    required String authorAlias,
    String? parentId,
    String? gifUrl,
  }) async {
    if (!SupabaseConfig.isConfigured) {
      throw Exception('La aplicación no está conectada a la base de datos.');
    }

    final userId = SupabaseService.currentUserId;
    if (userId == null) {
      throw Exception('Debes iniciar sesión para responder en el foro.');
    }

    try {
      final commentMap = {
        'post_id': postId,
        'content': content.trim(),
        'author_alias': AnonymousAliasGenerator.ensureValidForBackend(
          authorAlias,
        ),
        'user_id': userId,
        'parent_id': (parentId != null && parentId.trim().isNotEmpty)
            ? parentId.trim()
            : null,
        'gif_url': gifUrl?.trim().isEmpty == true ? null : gifUrl?.trim(),
        'moderation_status': 0,
      };

      const selectColumns =
          'id, post_id, parent_id, content, author_alias, author_hash, gif_url, created_at, moderation_status, is_op, likes_count, deleted_at';

      final res = await SupabaseService.client
          .from('comments')
          .insert(commentMap)
          .select(selectColumns)
          .single()
          .timeout(const Duration(seconds: 12));

      int? avatarColorIndex;
      int? avatarIconIndex;
      try {
        final profile = await LocalStorageService.getUserProfile();
        avatarColorIndex = profile.avatarColorIndex;
        avatarIconIndex = profile.avatarIconIndex;
      } catch (_) {}

      final comment = PostComment.fromMap(
        Map<String, dynamic>.from(res),
      ).copyWith(
        isMine: true,
        avatarColorIndex: avatarColorIndex,
        avatarIconIndex: avatarIconIndex,
      );
      await CacheService.invalidateAll(_cacheNamespace);
      return comment;
    } catch (e) {
      debugPrint('Error al agregar comentario: $e');
      rethrow;
    }
  }

  /// Obtiene una publicación individual por ID (usado al abrir enlaces compartidos `/foro/:postId`).
  static Future<Post?> fetchPostById(String postId) async {
    final trimmedId = postId.trim();
    if (trimmedId.isEmpty || !SupabaseConfig.isConfigured) return null;

    final currentUserId = SupabaseService.currentUserId;
    try {
      final response = await SupabaseService.client
          .from('posts')
          .select(_postFallbackColumns)
          .eq('id', trimmedId)
          .isFilter('deleted_at', null)
          .neq('moderation_status', 2)
          .limit(1)
          .timeout(const Duration(seconds: 10));
      final List<dynamic> data = response as List<dynamic>;
      if (data.isEmpty) return null;
      final hydrated = await _hydratePosts(data, currentUserId);
      return hydrated.isEmpty ? null : hydrated.first;
    } catch (e) {
      debugPrint('Error cargando publicación por ID ($trimmedId): $e');
      return null;
    }
  }

  static Future<int?> incrementShareCount(String postId) async {
    if (!SupabaseConfig.isConfigured || postId.trim().isEmpty) return null;
    try {
      final res = await SupabaseService.client.rpc(
        'increment_post_share',
        params: {'p_post_id': postId},
      );
      await CacheService.invalidateAll(_cacheNamespace);
      if (res is int) return res;
      return int.tryParse(res?.toString() ?? '');
    } catch (e) {
      debugPrint('Error al incrementar shares_count del post: $e');
      return null;
    }
  }

  /// Soft delete de un post previa verificación de retención legal (is_legal_hold).
  /// Si no hay retención legal, también elimina sus imágenes y videos en R2.
  static Future<bool> softDeletePost(String postId) async {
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
        debugPrint(
          'Post $postId está bajo retención legal y no puede eliminarse.',
        );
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

      await CacheService.invalidateAll(_cacheNamespace);
      return true;
    } on PostgrestException catch (e) {
      debugPrint('Error Postgrest al soft delete post: $e');
      return false;
    } catch (e) {
      debugPrint('Error al soft delete post: $e');
      return false;
    }
  }

  /// Soft delete de un comentario previa verificación de retención legal (is_legal_hold).
  /// Retorna false si existe legal hold o si ocurre un fallo.
  static Future<bool> softDeleteComment(String commentId) async {
    if (!SupabaseConfig.isConfigured) return true;
    try {
      final check = await SupabaseService.client
          .from('comments')
          .select('is_legal_hold')
          .eq('id', commentId)
          .maybeSingle();

      if (check != null && check['is_legal_hold'] == true) {
        debugPrint(
          'Comentario $commentId está bajo retención legal y no puede eliminarse.',
        );
        return false;
      }

      await SupabaseService.client
          .from('comments')
          .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', commentId);

      await CacheService.invalidateAll(_cacheNamespace);
      return true;
    } on PostgrestException catch (e) {
      debugPrint('Error Postgrest al soft delete comment: $e');
      return false;
    } catch (e) {
      debugPrint('Error al soft delete comment: $e');
      return false;
    }
  }

  static Future<bool> reportPost({
    required String postId,
    required String reason,
    String? details,
  }) async {
    if (!SupabaseConfig.isConfigured) {
      throw Exception('La aplicación no está conectada a la base de datos.');
    }
    try {
      final res = await SupabaseService.client.rpc(
        'report_forum_post',
        params: {
          'p_post_id': postId,
          'p_reason': reason.trim(),
          'p_details': details?.trim(),
        },
      );
      return res == true;
    } catch (e) {
      debugPrint('Error reportando post: $e');
      return false;
    }
  }

  static Future<bool> reportComment({
    required String commentId,
    required String reason,
    String? details,
  }) async {
    if (!SupabaseConfig.isConfigured) {
      throw Exception('La aplicación no está conectada a la base de datos.');
    }
    try {
      final res = await SupabaseService.client.rpc(
        'report_forum_comment',
        params: {
          'p_comment_id': commentId,
          'p_reason': reason.trim(),
          'p_details': details?.trim(),
        },
      );
      return res == true;
    } catch (e) {
      debugPrint('Error reportando comentario: $e');
      return false;
    }
  }

  static Future<bool> reportUser({
    required String reportedUserId,
    required String reportedAlias,
    required String reason,
  }) async {
    if (!SupabaseConfig.isConfigured) {
      throw Exception('La aplicación no está conectada a la base de datos.');
    }
    try {
      await SupabaseService.client.from('entity_reports').insert({
        'reporter_id': SupabaseService.currentUserId,
        'entity_type': 'user',
        'entity_id': reportedUserId,
        'reported_user_id': reportedUserId,
        'reason': reason.trim(),
        'moderation_status': 0,
        'metadata': {'reported_user_alias': reportedAlias},
      });
      return true;
    } catch (e) {
      debugPrint('Error reportando usuario: $e');
      return false;
    }
  }

  /// Obtiene los canales del foro consultando la tabla `categorias_foro` en Supabase
  static Future<List<ForumChannel>> fetchForumChannels() async {
    if (!SupabaseConfig.isConfigured) {
      return List<ForumChannel>.from(ForumChannel.defaultChannels);
    }

    try {
      final response = await SupabaseService.client
          .from('categorias_foro')
          .select(
            'id, nombre, descripcion, slug, icon, sort_order, is_active, is_system',
          )
          .order('sort_order')
          .order('id')
          .timeout(const Duration(seconds: 8));

      final List<dynamic> data = response as List<dynamic>;
      if (data.isEmpty) {
        return List<ForumChannel>.from(ForumChannel.defaultChannels);
      }

      // El backend es la fuente de verdad: se respeta el orden y los metadatos
      // definidos desde Zanate-admin, incluyendo canales nuevos.
      final List<ForumChannel> channels = [];
      for (final row in data) {
        final active = row['is_active'];
        if (active is bool && !active) continue;

        final id = row['id']?.toString() ?? '';
        if (id.isEmpty) continue;

        final nombre = row['nombre']?.toString() ?? id;
        channels.add(
          ForumChannel.fromDbCategory(
            id: id,
            nombre: nombre,
            descripcion: row['descripcion']?.toString(),
            slug: row['slug']?.toString(),
            icon: row['icon']?.toString(),
            isSystem: row['is_system'] == true,
          ),
        );
      }

      if (channels.isEmpty) {
        return List<ForumChannel>.from(ForumChannel.defaultChannels);
      }

      return channels;
    } catch (e) {
      debugPrint('Error al obtener canales desde categorias_foro: $e');
      return List<ForumChannel>.from(ForumChannel.defaultChannels);
    }
  }

  /// Obtiene los canales configurados para un servidor concreto.
  ///
  /// Cada servidor puede tener un catálogo distinto; si no tiene filas, se usa
  /// la plantilla global (`categorias_foro`) y finalmente los defaults locales.
  static Future<List<ForumChannel>> fetchServerChannels(
    ForumServer server,
  ) async {
    if (server.isGroups) {
      return List<ForumChannel>.from(ForumChannel.defaultChannels);
    }
    if (!SupabaseConfig.isConfigured) {
      return List<ForumChannel>.from(ForumChannel.defaultChannels);
    }

    try {
      final response = await SupabaseService.client
          .from('forum_server_channels')
          .select(
            'id, nombre, descripcion, slug, icon, sort_order, is_active, is_system',
          )
          .eq('server_id', server.id)
          .eq('is_active', true)
          .order('sort_order')
          .order('id')
          .timeout(const Duration(seconds: 8));

      final List<dynamic> data = response as List<dynamic>;
      if (data.isEmpty) {
        return await fetchForumChannels();
      }

      final channels = <ForumChannel>[];
      for (final row in data) {
        final id = row['id']?.toString() ?? '';
        if (id.isEmpty) continue;
        channels.add(
          ForumChannel.fromDbCategory(
            id: id,
            nombre: row['nombre']?.toString() ?? id,
            descripcion: row['descripcion']?.toString(),
            slug: row['slug']?.toString(),
            icon: row['icon']?.toString(),
            isSystem: row['is_system'] == true,
          ),
        );
      }

      return channels.isEmpty
          ? List<ForumChannel>.from(ForumChannel.defaultChannels)
          : channels;
    } catch (e) {
      debugPrint('Error al obtener canales de ${server.id}: $e');
      return fetchForumChannels();
    }
  }

  /// Obtiene el catálogo de espacios (`forum_servers`) desde Supabase.
  ///
  /// Devuelve el rail, los subservidores de Grupos y las opciones del selector
  /// de espacios. Si la consulta falla, retorna el catálogo local de respaldo.
  static Future<ForumServerCatalog> fetchForumServers() async {
    if (!SupabaseConfig.isConfigured) {
      return ForumServerCatalog.fallback();
    }

    try {
      final response = await SupabaseService.client
          .from('forum_servers')
          .select(
            'id, nombre, short_code, descripcion, icon, color_hex, facultad_id, '
            'facultad_nombre, carrera_id, is_groups, show_in_rail, is_active, '
            'is_system, sort_order, logo_asset, parent_id, server_kind, scope_key',
          )
          .eq('is_active', true)
          .order('sort_order')
          .order('id')
          .timeout(const Duration(seconds: 8));

      final List<dynamic> data = response as List<dynamic>;
      if (data.isEmpty) return ForumServerCatalog.fallback();

      final servers = data
          .map((row) => ForumServer.fromDbServer(row as Map<String, dynamic>))
          .where((server) => server.id.isNotEmpty)
          .toList();

      final rail = servers
          .where((server) => server.showInRail)
          .toList(growable: false);
      final groups = servers
          .where((server) => server.isGroups && !server.showInRail)
          .toList(growable: false);
      final picker = servers
          .where((server) => !server.isGroups && !server.showInRail)
          .toList(growable: false);

      final children = <String, List<ForumServer>>{};
      for (final server in servers) {
        final parent = server.parentId;
        if (parent == null || parent.isEmpty) continue;
        children.putIfAbsent(parent, () => <ForumServer>[]).add(server);
      }

      if (rail.isEmpty) return ForumServerCatalog.fallback();

      return ForumServerCatalog(
        rail: rail,
        groups: groups,
        picker: picker,
        children: children,
      );
    } catch (e) {
      debugPrint('Error al obtener espacios desde forum_servers: $e');
      return ForumServerCatalog.fallback();
    }
  }

  /// Obtiene la estructura de servidores de facultades y carreras oficiales desde la DB
  static Future<List<ForumFaculty>> fetchForumFaculties() async {
    if (!SupabaseConfig.isConfigured) {
      return ForumFaculty.defaultFaculties;
    }

    try {
      final facsRes = await SupabaseService.client
          .from('facultades')
          .select('id, codigo, nombre')
          .order('codigo')
          .timeout(const Duration(seconds: 8));
      final carsRes = await SupabaseService.client
          .from('carreras')
          .select('id, facultad_id, codigo, nombre')
          .order('codigo')
          .timeout(const Duration(seconds: 8));

      final List<dynamic> facsData = facsRes as List<dynamic>;
      final List<dynamic> carsData = carsRes as List<dynamic>;

      if (facsData.isEmpty || carsData.isEmpty) {
        return ForumFaculty.defaultFaculties;
      }

      final Map<String, ForumCareerItem> careerMeta = {};
      final Map<String, ForumFaculty> facultyMeta = {};
      for (final f in ForumFaculty.defaultFaculties) {
        facultyMeta[f.id] = f;
        for (final c in f.careers) {
          careerMeta[c.id] = c;
        }
      }

      final Map<String, List<ForumCareerItem>> careersByFacultad = {};
      for (final row in carsData) {
        final carId = row['id']?.toString() ?? '';
        var facId = row['facultad_id']?.toString() ?? '';
        var nombre = row['nombre']?.toString() ?? '';
        final codigo = row['codigo']?.toString() ?? '';

        nombre = nombre
            .replaceAll('(Campus Central)', '')
            .replaceAll('(Extensión)', ' - Extensión')
            .replaceAll(RegExp(r'\s*\([^)]*\)'), '')
            .replaceAll(
              RegExp(
                r'\s*[/|-]\s*(Cursos Básicos|General).*',
                caseSensitive: false,
              ),
              '',
            )
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();

        if (carId == 'area_comun' ||
            nombre.toLowerCase().contains('área común') ||
            nombre.toLowerCase().contains('area comun')) {
          facId = '08';
          nombre = 'Área Común';
        }

        final existing = careerMeta[carId];
        final shortCode =
            existing?.shortCode ??
            (codigo.isNotEmpty && codigo.length <= 6
                ? codigo
                : (carId.length > 4
                      ? carId.substring(0, 4).toUpperCase()
                      : carId.toUpperCase()));

        careersByFacultad
            .putIfAbsent(facId, () => [])
            .add(
              ForumCareerItem(
                id: carId,
                name: nombre,
                shortCode: shortCode,
                icon: existing?.icon ?? Icons.school_outlined,
                facultadId: facId,
                codigo: codigo,
              ),
            );
      }

      careersByFacultad.remove('todas');

      final ingCareers = careersByFacultad.putIfAbsent('08', () => []);
      final areaComunIndex = ingCareers.indexWhere((c) => c.id == 'area_comun');
      final ForumCareerItem defaultAreaComun =
          careerMeta['area_comun'] ??
          const ForumCareerItem(
            id: 'area_comun',
            name: 'Área Común',
            shortCode: 'BAS',
            icon: Icons.auto_stories,
            facultadId: '08',
          );
      if (areaComunIndex == -1) {
        ingCareers.insert(0, defaultAreaComun);
      } else {
        final existingItem = ingCareers.removeAt(areaComunIndex);
        ingCareers.insert(
          0,
          existingItem.copyWith(
            name: 'Área Común',
            shortCode: 'BAS',
            icon: Icons.auto_stories,
            facultadId: '08',
          ),
        );
      }

      final List<ForumFaculty> faculties = [];
      for (final facRow in facsData) {
        final facId = facRow['id']?.toString() ?? '';
        var nombre = facRow['nombre']?.toString() ?? '';
        final codigo = facRow['codigo']?.toString() ?? '';

        nombre = nombre
            .replaceAll(RegExp(r'\s*\([^)]*\)'), '')
            .replaceAll(
              RegExp(r'\s*[/|-]\s*General.*', caseSensitive: false),
              '',
            )
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();

        final existing = facultyMeta[facId];
        final careers = careersByFacultad[facId] ?? existing?.careers ?? [];

        faculties.add(
          ForumFaculty(
            id: facId,
            name: nombre,
            shortCode:
                existing?.shortCode ??
                (codigo.isNotEmpty ? codigo : facId.toUpperCase()),
            icon: existing?.icon ?? Icons.school,
            color: existing?.color ?? const Color(0xFF004B87),
            careers: careers,
          ),
        );
      }

      final defaultRoot = ForumFaculty.defaultFaculties.first;
      final todasIndex = faculties.indexWhere((f) => f.id == 'todas');
      ForumFaculty todasFaculty;
      if (todasIndex != -1) {
        final existingTodas = faculties.removeAt(todasIndex);
        todasFaculty = existingTodas.copyWith(
          name: 'Todas las Facultades',
          shortCode: 'USAC',
          icon: Icons.school,
          careers: defaultRoot.careers,
        );
      } else {
        todasFaculty = defaultRoot;
      }
      faculties.insert(0, todasFaculty);

      return faculties;
    } catch (e) {
      debugPrint('Error al obtener facultades y carreras de la DB: $e');
      return ForumFaculty.defaultFaculties;
    }
  }

  /// Obtiene los 5 servidores o subservidores más populares del foro,
  /// basado en cantidad de publicaciones, volumen de reacciones y frescura/recencia temporal.
  static Future<List<PopularServerItem>> fetchPopularServers({
    List<ForumFaculty>? faculties,
  }) async {
    const cacheKey = 'popular_servers_top5';
    final cached = CacheService.get<List<PopularServerItem>>(
      _cacheNamespace,
      cacheKey,
    );
    if (cached != null) return List<PopularServerItem>.from(cached);

    if (!SupabaseConfig.isConfigured) {
      return const [];
    }

    try {
      final res = await SupabaseService.client
          .from('posts')
          .select('id, carrera, likes, created_at')
          .isFilter('deleted_at', null)
          .neq('moderation_status', 2)
          .order('created_at', ascending: false)
          .limit(300)
          .timeout(const Duration(seconds: 8));

      final data = res as List<dynamic>;
      if (data.isEmpty) {
        return const [];
      }

      final allFaculties = faculties ?? ForumFaculty.defaultFaculties;

      final Map<String, int> postsCountByCarrera = {};
      final Map<String, int> likesCountByCarrera = {};
      final Map<String, double> scoreByCarrera = {};
      final Map<String, DateTime> latestDateByCarrera = {};
      final now = DateTime.now();

      for (final row in data) {
        final carrera = row['carrera']?.toString() ?? 'todas';
        final likes = (row['likes'] is int)
            ? row['likes'] as int
            : int.tryParse(row['likes']?.toString() ?? '0') ?? 0;
        final createdAtStr = row['created_at']?.toString();
        final createdAt = createdAtStr != null
            ? DateTime.tryParse(createdAtStr)
            : null;

        postsCountByCarrera[carrera] = (postsCountByCarrera[carrera] ?? 0) + 1;
        likesCountByCarrera[carrera] =
            (likesCountByCarrera[carrera] ?? 0) + likes;

        double recencyBonus = 0.5;
        if (createdAt != null) {
          final diff = now.difference(createdAt);
          if (diff.inHours <= 24) {
            recencyBonus = 5.0;
          } else if (diff.inDays <= 3) {
            recencyBonus = 3.0;
          } else if (diff.inDays <= 7) {
            recencyBonus = 2.0;
          } else if (diff.inDays <= 30) {
            recencyBonus = 1.0;
          }

          if (latestDateByCarrera[carrera] == null ||
              createdAt.isAfter(latestDateByCarrera[carrera]!)) {
            latestDateByCarrera[carrera] = createdAt;
          }
        }

        final postScore = 2.0 + (likes * 1.0) + recencyBonus;
        scoreByCarrera[carrera] = (scoreByCarrera[carrera] ?? 0.0) + postScore;
      }

      final List<PopularServerItem> results = [];

      for (final entry in scoreByCarrera.entries) {
        final carreraId = entry.key;
        final score = entry.value;
        final pCount = postsCountByCarrera[carreraId] ?? 0;
        final lCount = likesCountByCarrera[carreraId] ?? 0;
        final lDate = latestDateByCarrera[carreraId];

        ForumFaculty? foundFac;
        ForumCareerItem? foundCareer;

        for (final f in allFaculties) {
          for (final c in f.careers) {
            if (c.id == carreraId) {
              foundFac = f;
              foundCareer = c;
              break;
            }
          }
          if (foundCareer != null) break;
        }

        if (foundCareer != null && foundFac != null) {
          final server = ForumServer(
            id: foundCareer.id,
            name: foundCareer.name,
            shortCode: foundCareer.shortCode,
            icon: foundCareer.icon,
            facultadId: foundFac.id,
            carreraId: foundCareer.id,
            description: 'Espacio de discusión para ${foundCareer.name}.',
            color: foundFac.color,
          );

          results.add(
            PopularServerItem(
              server: server,
              facultyName: foundFac.name,
              postCount: pCount,
              likesCount: lCount,
              score: score,
              latestPostDate: lDate,
            ),
          );
        }
      }

      results.sort((a, b) => b.score.compareTo(a.score));

      final top5 = results.take(5).toList();

      CacheService.set(
        _cacheNamespace,
        cacheKey,
        List<PopularServerItem>.from(top5),
      );
      return top5;
    } catch (e) {
      debugPrint('Error obteniendo servidores populares: $e');
      return const [];
    }
  }
}
