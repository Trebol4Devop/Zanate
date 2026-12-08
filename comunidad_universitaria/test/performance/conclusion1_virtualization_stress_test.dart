import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:comunidad_universitaria/core/config/app_theme.dart';
import 'package:comunidad_universitaria/core/config/supabase_config.dart';
import 'package:comunidad_universitaria/core/models/marketplace_item.dart';
import 'package:comunidad_universitaria/core/models/marketplace_seller_status.dart';
import 'package:comunidad_universitaria/core/models/post.dart';
import 'package:comunidad_universitaria/core/models/seller_profile.dart';
import 'package:comunidad_universitaria/core/services/cache_service.dart';
import 'package:comunidad_universitaria/core/services/supabase_service.dart';
import 'package:comunidad_universitaria/features/forum/screens/post_detail_screen.dart';
import 'package:comunidad_universitaria/features/forum/widgets/comment_item.dart';
import 'package:comunidad_universitaria/features/marketplace/screens/marketplace_screen.dart';
import 'package:comunidad_universitaria/features/marketplace/screens/my_sales_screen.dart';
import 'package:comunidad_universitaria/features/marketplace/screens/product_detail_screen.dart';
import 'package:comunidad_universitaria/features/marketplace/screens/saved_listings_screen.dart';
import 'package:comunidad_universitaria/features/marketplace/screens/store_profile_screen.dart';
import 'package:comunidad_universitaria/features/marketplace/widgets/marketplace_card.dart';
import '../helpers/fake_postgrest.dart';
import '../helpers/test_setup.dart';

List<MarketplaceItem> _buildItems(
  int count, {
  String prefix = 'item',
  bool includeDeals = false,
}) {
  final now = DateTime(2026, 12, 1, 12);
  return List.generate(count, (i) {
    final isFree = includeDeals && (i % 5 == 0);
    return MarketplaceItem(
      id: '${prefix}_$i',
      title: 'Producto Universitario #$i - Calculadora y Apuntes',
      description:
          'Descripción detallada del artículo #$i en excelente estado para estudiantes USAC.',
      price: isFree ? 0.0 : (25.0 + (i % 200)),
      isFree: isFree,
      category: 'otros_articulos',
      facultad: 'ingenieria',
      sede: 'central',
      buildingCode: 'T-3',
      locationDetail: 'Frente a cafetería nivel 1',
      authorAlias: 'Estudiante #$i',
      sellerPublicId: 'seller_${i % 10}',
      imageUrls: const [],
      upvotes: includeDeals ? (i % 30) : 0,
      createdAt: now.subtract(Duration(minutes: i * 5)),
    );
  });
}

List<PostComment> _buildNestedComments({
  int roots = 30,
  int childrenPerRoot = 4,
}) {
  final now = DateTime(2026, 12, 1, 12);
  final result = <PostComment>[];
  for (int r = 0; r < roots; r++) {
    final rootId = 'c_root_$r';
    final l1 = <PostComment>[];
    for (int c = 0; c < childrenPerRoot; c++) {
      if (c == 0) {
        final l2 = PostComment(
          id: 'c_l2_${r}_$c',
          postId: 'post-stress-1',
          authorAlias: 'Respuesta N2 #$r',
          content: 'Confirmando horario y salón en el edificio T-3 ($r).',
          createdAt: now.subtract(Duration(minutes: r + 2)),
          parentId: 'c_l1_${r}_$c',
        );
        l1.add(
          PostComment(
            id: 'c_l1_${r}_$c',
            postId: 'post-stress-1',
            authorAlias: 'Respuesta N1 #$r.$c',
            content: 'Excelente aporte sobre la pregunta #$r.',
            createdAt: now.subtract(Duration(minutes: r + 1)),
            parentId: rootId,
            children: [l2],
          ),
        );
      } else {
        l1.add(
          PostComment(
            id: 'c_l1_${r}_$c',
            postId: 'post-stress-1',
            authorAlias: 'Respuesta N1 #$r.$c',
            content: 'Comentario de seguimiento #$r.$c en el hilo.',
            createdAt: now.subtract(Duration(minutes: r + c + 1)),
            parentId: rootId,
          ),
        );
      }
    }
    result.add(
      PostComment(
        id: rootId,
        postId: 'post-stress-1',
        authorAlias: 'Estudiante #$r',
        content:
            'Comentario raíz #$r con detalles importantes del curso y laboratorio.',
        createdAt: now.subtract(Duration(minutes: r)),
        children: l1,
      ),
    );
  }
  return result;
}

void main() {
  final Map<String, dynamic> report = {};

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  tearDownAll(() {
    debugPrint('BENCHMARK_TEST_RESULT:${jsonEncode(report)}');
  });

  setupTestLifecycle();

  void configureFakeMarketplace(List<MarketplaceItem> items) {
    final server = FakePostgrestServer();
    SupabaseConfig.debugOverrideConfigured = true;
    SupabaseService.debugClient = server.buildClient();

    final cacheKey = CacheService.buildKey({
      'user': SupabaseService.currentUserId ?? 'anon',
      'category': 'todos',
      'facultad': 'todas',
      'sede': 'todas',
      'onlyFree': false,
      'search': '',
    });
    CacheService.set('marketplace_items', cacheKey, items);
  }

  testWidgets('S1: MarketplaceScreen móvil 200 items estrés', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final items = _buildItems(200, prefix: 'mkt_m');
    configureFakeMarketplace(items);

    final swMount = Stopwatch()..start();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: MarketplaceScreen(
          activeAlias: 'Tester',
          onAliasChanged: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    swMount.stop();

    final mountedCards = find.byType(MarketplaceCard).evaluate().length;

    final scrollable = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first;
    final swScroll = Stopwatch()..start();
    for (int i = 0; i < 5; i++) {
      await tester.drag(scrollable, const Offset(0, -600));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    swScroll.stop();

    final mountedCardsAfterScroll =
        find.byType(MarketplaceCard).evaluate().length;

    report['S1_marketplace_mobile_200'] = {
      'mount_ms': swMount.elapsedMilliseconds,
      'mounted_cards': mountedCards,
      'mounted_cards_after_scroll': mountedCardsAfterScroll,
      'scroll_ms': swScroll.elapsedMilliseconds,
    };

    expect(find.byType(MarketplaceScreen), findsOneWidget);
    expect(mountedCards, lessThan(30));
    expect(mountedCardsAfterScroll, lessThan(30));
  });

  testWidgets('S2: MarketplaceScreen escritorio 200 items estrés', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final items = _buildItems(200, prefix: 'mkt_d');
    configureFakeMarketplace(items);

    final swMount = Stopwatch()..start();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: MarketplaceScreen(
          activeAlias: 'Tester',
          onAliasChanged: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    swMount.stop();

    final mountedCards = find.byType(MarketplaceCard).evaluate().length;

    final scrollable = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first;
    final swScroll = Stopwatch()..start();
    for (int i = 0; i < 5; i++) {
      await tester.drag(scrollable, const Offset(0, -600));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    swScroll.stop();

    report['S2_marketplace_desktop_200'] = {
      'mount_ms': swMount.elapsedMilliseconds,
      'mounted_cards': mountedCards,
      'scroll_ms': swScroll.elapsedMilliseconds,
    };

    expect(find.byType(MarketplaceScreen), findsOneWidget);
    expect(mountedCards, lessThan(30));
  });

  testWidgets('S3: StoreProfileScreen 120 items catálogo estrés', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    const prof = SellerProfile(
      publicId: 'seller-stress-1',
      displayName: 'Tienda Stress',
      businessName: 'Cafecito Ingeniería',
      isVerified: true,
    );
    final catalog = _buildItems(120, prefix: 'store');

    final swMount = Stopwatch()..start();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: StoreProfileScreen(
          sellerPublicId: 'seller-stress-1',
          initialProfile: prof,
          initialCatalog: catalog,
        ),
      ),
    );
    await tester.pumpAndSettle();
    swMount.stop();

    final mountedCatalogItems = find
        .textContaining('Producto Universitario #')
        .evaluate()
        .length;
    expect(find.text('120 disponibles'), findsOneWidget);
    expect(mountedCatalogItems, lessThan(30));

    final scrollable = find.byType(Scrollable).first;
    final swScroll = Stopwatch()..start();
    for (int i = 0; i < 5; i++) {
      await tester.drag(scrollable, const Offset(0, -500));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    swScroll.stop();

    report['S3_store_profile_120'] = {
      'mount_ms': swMount.elapsedMilliseconds,
      'mounted_catalog_items': mountedCatalogItems,
      'scroll_ms': swScroll.elapsedMilliseconds,
    };
  });

  testWidgets('S4: MySalesScreen 120 items inventario estrés', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    const status = MarketplaceSellerStatus(
      sellerType: 'student',
      planId: 'free',
      planName: 'Estudiante',
      canPublish: true,
      activeItems: 120,
      maxActiveItems: 0,
      remainingSlots: -1,
    );
    final listings = _buildItems(120, prefix: 'sales');

    final swMount = Stopwatch()..start();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: MySalesScreen(
          initialStatus: status,
          initialListings: listings,
          initialMetrics: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();
    swMount.stop();

    final mountedRows = find
        .textContaining('Producto Universitario #')
        .evaluate()
        .length;
    expect(find.text('Mis Publicaciones (120)'), findsOneWidget);
    expect(mountedRows, lessThan(25));

    final scrollable = find.byType(Scrollable).first;
    final swScroll = Stopwatch()..start();
    for (int i = 0; i < 5; i++) {
      await tester.drag(scrollable, const Offset(0, -500));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    swScroll.stop();

    report['S4_my_sales_120'] = {
      'mount_ms': swMount.elapsedMilliseconds,
      'mounted_rows': mountedRows,
      'scroll_ms': swScroll.elapsedMilliseconds,
    };
  });

  testWidgets('S5: SavedListingsScreen 120 items guardados estrés', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final saved = _buildItems(120, prefix: 'saved');

    final swMount = Stopwatch()..start();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: SavedListingsScreen(initialItems: saved),
      ),
    );
    await tester.pumpAndSettle();
    swMount.stop();

    final mountedCards = find.byType(MarketplaceCard).evaluate().length;
    expect(find.text('120 publicaciones guardadas'), findsOneWidget);
    expect(mountedCards, lessThan(25));

    final scrollable = find.byType(Scrollable).first;
    final swScroll = Stopwatch()..start();
    for (int i = 0; i < 5; i++) {
      await tester.drag(scrollable, const Offset(0, -500));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    swScroll.stop();

    report['S5_saved_listings_120'] = {
      'mount_ms': swMount.elapsedMilliseconds,
      'mounted_cards': mountedCards,
      'scroll_ms': swScroll.elapsedMilliseconds,
    };
  });

  testWidgets('S6: ProductDetailScreen 40 seller + 40 related estrés', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final mainItem = _buildItems(1, prefix: 'main').first;
    final sellerItems = _buildItems(40, prefix: 'seller_other');
    final relatedItems = _buildItems(40, prefix: 'related');

    final swMount = Stopwatch()..start();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: ProductDetailScreen(
          itemId: mainItem.id,
          initialItem: mainItem,
          initialSellerOtherItems: sellerItems,
          initialRelatedItems: relatedItems,
        ),
      ),
    );
    await tester.pumpAndSettle();
    swMount.stop();

    final mountedSecondaryTitles = find
        .textContaining('Producto Universitario #')
        .evaluate()
        .length;

    final scrollable = find.byType(Scrollable).first;
    final swScroll = Stopwatch()..start();
    for (int i = 0; i < 5; i++) {
      await tester.drag(scrollable, const Offset(0, -500));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    swScroll.stop();

    report['S6_product_detail_80'] = {
      'mount_ms': swMount.elapsedMilliseconds,
      'mounted_items': mountedSecondaryTitles,
      'scroll_ms': swScroll.elapsedMilliseconds,
    };

    expect(find.byType(ProductDetailScreen), findsOneWidget);
    expect(mountedSecondaryTitles, lessThan(25));
  });

  testWidgets('S7: PostDetailScreen 150 comentarios + 50 teclas estrés', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final post = Post(
      id: 'post-stress-1',
      title: 'Consulta de Prueba de Estrés en Foro',
      category: 'general',
      content: 'Contenido detallado del post principal.',
      authorAlias: 'Autor #1',
      likes: 12,
      createdAt: DateTime(2026, 12, 1, 10),
    );
    final comments = _buildNestedComments(roots: 30, childrenPerRoot: 4);

    final swMount = Stopwatch()..start();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: PostDetailScreen(
          initialPost: post,
          activeAlias: 'Comentarista #1',
          initialComments: comments,
        ),
      ),
    );
    await tester.pumpAndSettle();
    swMount.stop();

    final mountedComments = find.byType(CommentItemWidget).evaluate().length;

    // Medir scroll en comentarios
    final scrollable = find.byType(Scrollable).first;
    final swScroll = Stopwatch()..start();
    for (int i = 0; i < 5; i++) {
      await tester.drag(scrollable, const Offset(0, -500));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    swScroll.stop();

    // Regresar arriba y enfocar el compositor antes de medir las 50 pulsaciones
    await tester.drag(scrollable, const Offset(0, 2500));
    await tester.pumpAndSettle();

    final textField = find.byType(TextField);
    await tester.tap(textField);
    await tester.pumpAndSettle();

    int commentRebuilds = 0;
    int postDetailRebuilds = 0;
    int totalRebuilds = 0;
    final prevHook = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = (Element e, bool builtOnce) {
      totalRebuilds++;
      if (e.widget is PostDetailScreen) {
        postDetailRebuilds++;
      } else if (e.widget is CommentItemWidget) {
        commentRebuilds++;
      }
      prevHook?.call(e, builtOnce);
    };

    final swTyping = Stopwatch()..start();
    for (int i = 1; i <= 50; i++) {
      await tester.enterText(textField, 'a' * i);
      await tester.pump();
    }
    swTyping.stop();

    debugOnRebuildDirtyWidget = prevHook;

    report['S7_post_detail_150_comments'] = {
      'mount_ms': swMount.elapsedMilliseconds,
      'mounted_comments': mountedComments,
      'scroll_ms': swScroll.elapsedMilliseconds,
      'typing_50_chars_ms': swTyping.elapsedMilliseconds,
      'post_detail_rebuilds_during_typing': postDetailRebuilds,
      'comment_rebuilds_during_typing': commentRebuilds,
      'total_element_rebuilds_during_typing': totalRebuilds,
    };

    expect(find.byType(PostDetailScreen), findsOneWidget);
    expect(mountedComments, lessThan(35));
    expect(postDetailRebuilds, equals(0));
    // Al llegar ~47 caracteres el TextField crece a 2 líneas y SliverList solo
    // re-evalúa el viewport visible (<=10 ítems vs 9,000 reconstrucciones antes).
    expect(commentRebuilds, lessThanOrEqualTo(10));
  });
}
