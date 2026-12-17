import 'package:flutter_test/flutter_test.dart';
import 'package:comunidad_universitaria/features/map/services/supabase_campus_community_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SupabaseCampusCommunityRepository Tests', () {
    late SupabaseCampusCommunityRepository repository;

    setUp(() {
      repository = SupabaseCampusCommunityRepository();
    });

    test('Registra correctamente los esquemas sanitarios, cafeterias y general', () {
      final sanitarios = repository.getClassification('sanitarios');
      expect(sanitarios.category, equals('sanitarios'));
      expect(sanitarios.tiers.length, equals(5));
      expect(sanitarios.tiers.first.code, equals('templo_dioses'));

      final cafeterias = repository.getClassification('cafeterias');
      expect(cafeterias.category, equals('cafeterias'));
      expect(cafeterias.tiers.length, equals(4));

      final general = repository.getClassification('general');
      expect(general.category, equals('general'));
      expect(general.tiers.length, equals(4));
    });

    test('submitReview actualiza inmediatamente el repositorio local (Optimistic UI)', () {
      final review = repository.submitReview(
        targetId: 'sanitario-test-1',
        targetType: 'poi',
        targetCategory: 'sanitarios',
        rating: 5,
        comment: 'Excelente limpieza y siempre hay agua.',
        tags: const {
          'has_water': true,
          'has_soap': true,
          'is_clean': true,
        },
        authorAlias: 'IngSistemasTester',
      );

      expect(review.targetId, equals('sanitario-test-1'));
      expect(review.rating, equals(5));
      expect(review.classificationTier, equals('templo_dioses'));
      expect(review.authorAlias, equals('IngSistemasTester'));

      final reviews = repository.getReviews('sanitario-test-1');
      expect(reviews, contains(review));

      final aggregate = repository.getAggregate('sanitario-test-1', category: 'sanitarios');
      expect(aggregate.totalReviews, greaterThanOrEqualTo(1));
      expect(aggregate.averageRating, equals(5.0));
      expect(aggregate.classificationCode, equals('templo_dioses'));
    });

    test('toggleLikeReview alterna el estado de me gusta en memoria', () {
      final review = repository.submitReview(
        targetId: 't-3',
        targetType: 'building',
        targetCategory: 'general',
        rating: 4,
        comment: 'Buen edificio para estudiar.',
        authorAlias: 'Estudiante1',
      );

      expect(repository.isReviewLiked(review.id), isFalse);
      repository.toggleLikeReview('t-3', review.id);
      expect(repository.isReviewLiked(review.id), isTrue);
      repository.toggleLikeReview('t-3', review.id);
      expect(repository.isReviewLiked(review.id), isFalse);
    });
  });
}
