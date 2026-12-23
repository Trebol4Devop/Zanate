import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:comunidad_universitaria/core/config/app_theme.dart';
import 'package:comunidad_universitaria/features/rules/screens/rules_screen.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  Widget buildTestRules({bool isDarkMode = false}) {
    return MaterialApp(
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,
      home: const RulesScreen(),
    );
  }

  group('RulesScreen Widget Tests', () {
    testWidgets('Renderiza en pantalla móvil (400x800) sin desbordamientos', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildTestRules());
      await tester.pumpAndSettle();

      // Header
      expect(find.text('Normas y Descargo'), findsOneWidget);

      // Títulos de secciones
      expect(find.text('Convivencia'), findsOneWidget);
      expect(find.text('Marketplace'), findsOneWidget);
      expect(find.text('Descargo de responsabilidad'), findsOneWidget);
      expect(find.text('Portales oficiales USAC'), findsOneWidget);
    });

    testWidgets(
      'Renderiza en pantalla de escritorio (1200x800) en modo oscuro',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(buildTestRules(isDarkMode: true));
        await tester.pumpAndSettle();

        expect(
          find.text('Normas y Descargo'),
          findsOneWidget,
        );
        expect(find.byIcon(PhosphorIconsRegular.scales), findsWidgets);
      },
    );

    testWidgets('Muestra las 7 reglas comunitarias numeradas', (tester) async {
      tester.view.physicalSize = const Size(1200, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildTestRules());
      await tester.pumpAndSettle();

      // Verificar números de reglas
      for (int i = 1; i <= 7; i++) {
        expect(find.text('$i'), findsOneWidget);
      }

      // Verificar títulos de reglas (colapsadas por defecto, se expanden al tocar)
      expect(find.text('Respeto mutuo'), findsOneWidget);
      expect(find.text('Enlaces limpios'), findsOneWidget);
      expect(find.text('Sin fraude académico'), findsOneWidget);
      expect(find.text('Privacidad y seudónimos'), findsOneWidget);
      expect(find.text('Trato directo'), findsOneWidget);
      expect(find.text('Artículos prohibidos'), findsOneWidget);
      expect(find.text('Entregas seguras'), findsOneWidget);

      // Al tocar una regla muestra su descripción
      await tester.tap(find.text('Respeto mutuo'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Prohibido el acoso'), findsOneWidget);
    });

    testWidgets(
      'Muestra los chips de las unidades académicas / facultades oficiales',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(buildTestRules());
        await tester.pumpAndSettle();

        // Action chips de facultades
        expect(find.byType(ActionChip), findsWidgets);
        expect(
          find.widgetWithText(ActionChip, 'Facultad de Ingeniería'),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(ActionChip, 'Facultad de Ciencias Económicas'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Muestra la sección de Cumplimiento legal y privacidad con sus 3 artículos',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(buildTestRules());
        await tester.pumpAndSettle();

        expect(find.text('Cumplimiento legal y privacidad'), findsOneWidget);
        await tester.ensureVisible(find.text('Cumplimiento legal y privacidad'));
        await tester.tap(find.text('Cumplimiento legal y privacidad'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Art. 3:'), findsOneWidget);
        expect(
          find.textContaining('el proveedor no edita transmisiones ajenas'),
          findsOneWidget,
        );
        expect(find.textContaining('Art. 12/13/14/16:'), findsOneWidget);
        expect(
          find.textContaining(
            'suplantación, acceso ilícito, fraude y amenazas',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('Art. 20/21:'), findsOneWidget);
        expect(
          find.textContaining('retención de evidencia hasta 90 días'),
          findsOneWidget,
        );
      },
    );
  });
}
