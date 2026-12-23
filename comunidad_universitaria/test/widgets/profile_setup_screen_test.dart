import 'dart:math';

import 'package:comunidad_universitaria/core/services/profile_service.dart';
import 'package:comunidad_universitaria/features/onboarding/screens/profile_setup_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('permite elegir alias y avatar en dos pasos', (tester) async {
    String? savedAlias;
    int? savedColor;
    int? savedIcon;
    bool completed = false;

    await tester.pumpWidget(
      MaterialApp(
        home: ProfileSetupScreen(
          initialStatus: const ProfileSetupStatus(
            alias: null,
            avatarColorIndex: null,
            avatarIconIndex: null,
          ),
          saveAliasFn: (raw) async {
            savedAlias = raw;
            return raw;
          },
          saveAvatarFn: (c, i) async {
            savedColor = c;
            savedIcon = i;
          },
          onCompleted: (alias, c, i) {
            completed = true;
          },
        ),
      ),
    );

    expect(find.text('Elige tu alias'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'ZanatePro');
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();

    expect(savedAlias, 'ZanatePro');
    expect(find.text('Elige tu avatar'), findsOneWidget);

    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(savedColor, 0);
    expect(savedIcon, 0);
    expect(completed, isTrue);
  });

  testWidgets('si se omite alias y avatar genera valores una sola vez', (
    tester,
  ) async {
    String? savedAlias;
    int? savedColor;
    int? savedIcon;
    int aliasGenCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: ProfileSetupScreen(
          initialStatus: const ProfileSetupStatus(
            alias: null,
            avatarColorIndex: null,
            avatarIconIndex: null,
          ),
          generateAliasFn: () {
            aliasGenCalls++;
            return 'Buho Nocturno';
          },
          random: Random(42),
          saveAliasFn: (raw) async {
            savedAlias = raw;
            return raw;
          },
          saveAvatarFn: (c, i) async {
            savedColor = c;
            savedIcon = i;
          },
          onCompleted: (_, _, _) {},
        ),
      ),
    );

    await tester.tap(find.text('Omitir'));
    await tester.pumpAndSettle();

    expect(aliasGenCalls, 1);
    expect(savedAlias, 'Buho Nocturno');
    expect(find.text('Elige tu avatar'), findsOneWidget);

    await tester.tap(find.text('Omitir'));
    await tester.pumpAndSettle();

    expect(savedColor, isNotNull);
    expect(savedIcon, isNotNull);
  });

  test('perfil existente con alias no activa onboarding ni se modifica', () {
    const existing = ProfileSetupStatus(
      alias: 'MiAlias',
      avatarColorIndex: null,
      avatarIconIndex: null,
    );
    expect(existing.needsAlias, isFalse);
    expect(existing.needsSetup, isFalse);
  });
}
