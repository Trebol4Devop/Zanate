import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:comunidad_universitaria/core/config/app_theme.dart';
import 'package:comunidad_universitaria/features/shared/widgets/identity_badge_chip.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('IdentityBadgeChip Tests', () {
    testWidgets('Modo forumAnonymous muestra seudónimo y badge de privacidad', (tester) async {
      bool switched = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: IdentityBadgeChip(
              mode: IdentityMode.forumAnonymous,
              displayName: 'Estudiante Rebelde #404',
              onSwitchIdentity: () {
                switched = true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(PhosphorIconsRegular.user), findsOneWidget);
      expect(find.text('Autor: '), findsOneWidget);
      expect(find.text('Estudiante Rebelde #404'), findsOneWidget);
      expect(find.text('Perfil Estudiantil'), findsNothing);
      expect(find.text('Cambiar'), findsOneWidget);

      await tester.tap(find.text('Cambiar'));
      await tester.pumpAndSettle();

      expect(switched, isTrue);
    });

    testWidgets('Modo marketplaceVerified sin verificar muestra vendedor sin subtítulo y botón de engranaje', (tester) async {
      bool switched = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: IdentityBadgeChip(
              mode: IdentityMode.marketplaceVerified,
              displayName: 'Emprendedor Sancarlista',
              isVerified: false,
              onSwitchIdentity: () => switched = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(PhosphorIconsRegular.shieldCheck), findsOneWidget);
      expect(find.text('Vendedor: '), findsOneWidget);
      expect(find.text('Emprendedor Sancarlista'), findsOneWidget);
      expect(find.text('Perfil estudiantil de contacto directo'), findsNothing);
      expect(find.text('Ajustes'), findsNothing);
      expect(find.byIcon(PhosphorIconsRegular.gear), findsOneWidget);
      expect(find.text('Verificado'), findsNothing);

      await tester.tap(find.byIcon(PhosphorIconsRegular.gear));
      await tester.pumpAndSettle();
      expect(switched, isTrue);
    });

    testWidgets('Modo marketplaceVerified verificado muestra badge de Verificado e icono check', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: IdentityBadgeChip(
              mode: IdentityMode.marketplaceVerified,
              displayName: 'Carlos Mario Gómez',
              carne: '202100123',
              isVerified: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(PhosphorIconsFill.sealCheck), findsOneWidget);
      expect(find.text('Carlos Mario Gómez'), findsOneWidget);
      expect(find.text('Verificado'), findsOneWidget);
      expect(
        find.text('Identidad validada con carné institucional USAC'),
        findsNothing,
      );
    });
  });
}
