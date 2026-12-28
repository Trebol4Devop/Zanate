import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:comunidad_universitaria/core/config/app_theme.dart';
import 'package:comunidad_universitaria/core/models/marketplace_item.dart';
import 'package:comunidad_universitaria/features/marketplace/screens/product_detail_screen.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  Widget buildTestScreen(
    MarketplaceItem item, {
    List<MarketplaceItem>? sellerOtherItems,
    List<MarketplaceItem>? relatedItems,
  }) {
    return MaterialApp(
      theme: AppTheme.lightTheme,
      home: ProductDetailScreen(
        itemId: item.id,
        initialItem: item,
        initialSellerOtherItems: sellerOtherItems,
        initialRelatedItems: relatedItems,
      ),
    );
  }

  group('ProductDetailScreen Tests', () {
    testWidgets('Verifica bloques 1-4 con un artículo disponible', (tester) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final availableItem = MarketplaceItem(
        id: 'item-101',
        title: 'Calculadora HP Prime G2',
        description: 'Calculadora graficadora táctil en perfecto estado.',
        price: 950.0,
        status: 'available',
        category: 'electronica',
        sede: 'central',
        facultad: 'Ingeniería',
        buildingCode: 'T-3',
        locationDetail: 'Laboratorio de Física',
        authorAlias: 'Estudiante Emprendedor',
        sellerPublicId: 'sp-101',
        sellerBadgeText: 'Emprendedor Verificado',
        sellerIsOnCampus: true,
        sellerBuildingCode: 'T-3',
        contactWhatsapp: '50212345678',
        contactTelegram: 'usuario_test',
        imageUrls: ['https://example.com/img1.jpg', 'https://example.com/img2.jpg'],
        createdAt: DateTime.now().subtract(const Duration(hours: 2)),
      );

      await tester.pumpWidget(buildTestScreen(availableItem));
      await tester.pumpAndSettle();

      // Bloque 1: Galería / PageView
      expect(find.byType(PageView), findsOneWidget);
      expect(find.text('1/2'), findsOneWidget);

      // Bloque 2: Información principal
      expect(find.text('Calculadora HP Prime G2'), findsWidgets);
      expect(find.text('Q950.00'), findsOneWidget);
      expect(find.text('Disponible'), findsOneWidget);
      expect(find.text('Campus Central · Zona 12'), findsOneWidget);
      expect(find.text('INGENIERÍA'), findsOneWidget);
      expect(find.textContaining('T-3'), findsWidgets);

      // Bloque 3: Vendedor y presencia
      expect(find.text('Estudiante Emprendedor'), findsOneWidget);
      expect(find.text('Emprendedor Verificado'), findsOneWidget);
      expect(find.textContaining('Entregando ahora en edificio T-3'), findsOneWidget);
      expect(find.text('Ver tienda'), findsOneWidget);

      // Bloque 4: Acciones de contacto habilitadas
      expect(find.text('Contactar por WhatsApp'), findsOneWidget);
      expect(find.text('Telegram'), findsOneWidget);
      expect(
        find.textContaining('El contacto directo está deshabilitado'),
        findsNothing,
      );
    });

    testWidgets('Oculta y deshabilita botones de contacto cuando el artículo está vendido (isSold)', (tester) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final soldItem = MarketplaceItem(
        id: 'item-sold-99',
        title: 'Libro Física Universitaria Sears Zemansky',
        description: 'Volumen 1 en buen estado.',
        price: 180.0,
        status: 'sold',
        category: 'libros',
        sede: 'Campus Central',
        authorAlias: 'Vendedor Egresado',
        contactWhatsapp: '50212345678',
        createdAt: DateTime.now().subtract(const Duration(days: 3)),
      );

      await tester.pumpWidget(buildTestScreen(soldItem));
      await tester.pumpAndSettle();

      // Bloque 2: Estado Vendido
      expect(find.text('Vendido'), findsOneWidget);
      expect(find.text('Este artículo ya fue vendido.'), findsOneWidget);

      // Bloque 4: Deshabilitado / Oculto
      expect(find.text('Contactar por WhatsApp'), findsNothing);
      expect(
        find.text('El contacto directo está deshabilitado porque este artículo ya fue vendido.'),
        findsOneWidget,
      );
    });

    testWidgets('Muestra enlaces de referencia y ubicación opcional a coordinar', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final itemWithLinksAndNoLocation = MarketplaceItem(
        id: 'item-links-1',
        title: 'Tutoría de Cálculo 2',
        description: 'Sesiones virtuales o presenciales con material de apoyo.',
        price: 75.0,
        status: 'available',
        category: 'tutorias_academica',
        sede: 'todas',
        facultad: 'todas',
        buildingCode: '',
        locationDetail: '',
        authorAlias: 'Tutor USAC',
        contactWhatsapp: '50212345678',
        socialLinks: [
          'https://instagram.com/p/demo123',
          'https://example.com/catalogo',
        ],
        createdAt: DateTime.now().subtract(const Duration(hours: 1)),
      );

      await tester.pumpWidget(
        buildTestScreen(
          itemWithLinksAndNoLocation,
          sellerOtherItems: const [],
          relatedItems: const [],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Entrega a coordinar con el vendedor'), findsOneWidget);
      expect(find.text('Enlaces de referencia'), findsOneWidget);
      expect(find.text('Publicación en Instagram'), findsOneWidget);
      expect(find.text('example.com'), findsOneWidget);
      expect(find.text('Canales de contacto'), findsOneWidget);
    });

    testWidgets('Producto de estudiante prioriza emprendedores y locales antes que estudiantes', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final studentSource = MarketplaceItem(
        id: 'src-student',
        title: 'Cuadernos universitarios',
        description: 'Paquete de cuadernos nuevos.',
        price: 40.0,
        category: 'libros_materiales',
        sellerPlanId: 'free',
        authorAlias: 'Estudiante Origen',
        contactWhatsapp: '50211112222',
        createdAt: DateTime.now(),
      );

      final otherStudent = MarketplaceItem(
        id: 'rel-student',
        title: 'Alternativa Estudiante',
        description: 'Otro estudiante.',
        price: 38.0,
        category: 'libros_materiales',
        sellerPlanId: 'free',
        authorAlias: 'Otro Estudiante',
        createdAt: DateTime.now(),
      );

      final entrepreneur = MarketplaceItem(
        id: 'rel-pro',
        title: 'Alternativa Emprendedor',
        description: 'Emprendedor verificado.',
        price: 42.0,
        category: 'libros_materiales',
        sellerPlanId: 'pro_student',
        authorAlias: 'Emprendedor Pro',
        createdAt: DateTime.now(),
      );

      final localBiz = MarketplaceItem(
        id: 'rel-local',
        title: 'Alternativa Local',
        description: 'Local oficial.',
        price: 45.0,
        category: 'libros_materiales',
        sellerPlanId: 'business_local',
        sellerBusinessName: 'Librería Campus',
        authorAlias: 'Librería Campus',
        createdAt: DateTime.now(),
      );

      await tester.pumpWidget(
        buildTestScreen(
          studentSource,
          sellerOtherItems: const [],
          relatedItems: [otherStudent, entrepreneur, localBiz],
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Alternativa Estudiante'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Alternativa Emprendedor'), findsOneWidget);
      expect(find.text('Alternativa Local'), findsOneWidget);
      expect(find.text('Alternativa Estudiante'), findsOneWidget);

      final proPos = tester.getTopLeft(find.text('Alternativa Emprendedor')).dy;
      final localPos = tester.getTopLeft(find.text('Alternativa Local')).dy;
      final studentPos = tester.getTopLeft(find.text('Alternativa Estudiante')).dy;

      expect(proPos, lessThan(studentPos));
      expect(localPos, lessThan(studentPos));
    });

    testWidgets('Producto de emprendedor muestra únicamente otros emprendedores y locales', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final proSource = MarketplaceItem(
        id: 'src-pro',
        title: 'Brownies artesanales',
        description: 'Caja de 6 brownies caseros.',
        price: 55.0,
        category: 'comida_postres',
        sellerPlanId: 'pro_student',
        authorAlias: 'Emprendedor Origen',
        contactWhatsapp: '50211112222',
        createdAt: DateTime.now(),
      );

      final otherStudent = MarketplaceItem(
        id: 'rel-student',
        title: 'Postre de Estudiante',
        description: 'No debe aparecer.',
        price: 25.0,
        category: 'comida_postres',
        sellerPlanId: 'free',
        authorAlias: 'Estudiante Free',
        createdAt: DateTime.now(),
      );

      final otherPro = MarketplaceItem(
        id: 'rel-pro',
        title: 'Galletas Emprendedor',
        description: 'Debe aparecer.',
        price: 30.0,
        category: 'comida_postres',
        sellerPlanId: 'pro_student',
        authorAlias: 'Otro Emprendedor',
        createdAt: DateTime.now(),
      );

      final localBiz = MarketplaceItem(
        id: 'rel-local',
        title: 'Pastel Local Oficial',
        description: 'Debe aparecer.',
        price: 60.0,
        category: 'comida_postres',
        sellerPlanId: 'business_local',
        sellerBusinessName: 'Cafetería Central',
        authorAlias: 'Cafetería Central',
        createdAt: DateTime.now(),
      );

      await tester.pumpWidget(
        buildTestScreen(
          proSource,
          sellerOtherItems: const [],
          relatedItems: [otherStudent, otherPro, localBiz],
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('También te puede interesar'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Galletas Emprendedor'), findsOneWidget);
      expect(find.text('Pastel Local Oficial'), findsOneWidget);
      expect(find.text('Postre de Estudiante'), findsNothing);
    });

    testWidgets('Producto de local oculta alternativas de terceros y solo muestra más productos del local', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final localSource = MarketplaceItem(
        id: 'src-local',
        title: 'Café Americano',
        description: 'Café recién molido.',
        price: 18.0,
        category: 'comida_postres',
        sellerPlanId: 'business_local',
        sellerPublicId: 'sp-local-1',
        sellerBusinessName: 'Café del Campus',
        authorAlias: 'Café del Campus',
        contactWhatsapp: '50211112222',
        createdAt: DateTime.now(),
      );

      final sameLocalItem = MarketplaceItem(
        id: 'local-other-1',
        title: 'Capuchino Especial',
        description: 'Del mismo local.',
        price: 24.0,
        category: 'comida_postres',
        sellerPlanId: 'business_local',
        sellerBusinessName: 'Café del Campus',
        authorAlias: 'Café del Campus',
        createdAt: DateTime.now(),
      );

      final thirdPartyItem = MarketplaceItem(
        id: 'third-party-1',
        title: 'Producto Tercero',
        description: 'No debe mostrarse.',
        price: 20.0,
        category: 'comida_postres',
        sellerPlanId: 'pro_student',
        authorAlias: 'Tercero',
        createdAt: DateTime.now(),
      );

      await tester.pumpWidget(
        buildTestScreen(
          localSource,
          sellerOtherItems: [sameLocalItem],
          relatedItems: [thirdPartyItem],
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Más productos de Café del Campus'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Más productos de Café del Campus'), findsOneWidget);
      expect(find.text('Capuchino Especial'), findsOneWidget);
      expect(find.text('También te puede interesar'), findsNothing);
      expect(find.text('Producto Tercero'), findsNothing);
    });
  });
}
