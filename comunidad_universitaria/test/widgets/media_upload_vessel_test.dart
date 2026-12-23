import 'package:comunidad_universitaria/features/shared/widgets/media_upload_vessel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('MediaUploadVessel renderiza porcentaje y etiqueta sin errores', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              Positioned.fill(
                child: ColoredBox(
                  color: Color(0xDD000000),
                  child: Center(
                    child: MediaUploadVessel(
                      progress: 0.42,
                      label: 'Subiendo video',
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Subiendo video'), findsOneWidget);
    expect(find.text('42%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
