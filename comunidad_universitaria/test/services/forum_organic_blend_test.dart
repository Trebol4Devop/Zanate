import 'package:comunidad_universitaria/core/models/post.dart';
import 'package:comunidad_universitaria/core/services/forum_service.dart';
import 'package:flutter_test/flutter_test.dart';

Post _makePost(
  String id, {
  required DateTime createdAt,
  int likes = 0,
  int comments = 0,
  bool pinned = false,
}) {
  return Post(
    id: id,
    title: 'Post $id',
    category: 'general',
    content: 'Contenido $id',
    authorAlias: 'Autor',
    likes: likes,
    commentsCount: comments,
    createdAt: createdAt,
    isPinned: pinned,
  );
}

void main() {
  test(
    'blendOrganicFeed mantiene fijados arriba, mezcla populares con recientes y rota entre semillas',
    () {
      final now = DateTime.utc(2026, 12, 23, 12, 0);
      final posts = [
        _makePost('pin', createdAt: now.subtract(const Duration(days: 5)), pinned: true),
        _makePost('hot1', createdAt: now.subtract(const Duration(hours: 20)), likes: 40, comments: 10),
        _makePost('hot2', createdAt: now.subtract(const Duration(hours: 18)), likes: 30, comments: 8),
        _makePost('hot3', createdAt: now.subtract(const Duration(hours: 16)), likes: 25, comments: 5),
        _makePost('new1', createdAt: now.subtract(const Duration(minutes: 2)), likes: 0),
        _makePost('new2', createdAt: now.subtract(const Duration(minutes: 5)), likes: 1),
        _makePost('new3', createdAt: now.subtract(const Duration(minutes: 10)), likes: 0),
        _makePost('new4', createdAt: now.subtract(const Duration(minutes: 15)), likes: 2),
      ];

      final blendA = ForumService.blendOrganicFeed(posts, rotationSeed: 1);
      final blendB = ForumService.blendOrganicFeed(posts, rotationSeed: 2);

      // Conserva todos los elementos sin duplicados
      expect(blendA.length, posts.length);
      expect(blendA.map((p) => p.id).toSet().length, posts.length);

      // El post fijado siempre va primero
      expect(blendA.first.id, 'pin');
      expect(blendB.first.id, 'pin');

      // Dos semillas distintas producen orden rotado
      expect(
        blendA.map((p) => p.id).toList(),
        isNot(equals(blendB.map((p) => p.id).toList())),
      );
    },
  );
}
