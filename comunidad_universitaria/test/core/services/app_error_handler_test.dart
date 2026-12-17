import 'dart:async';
import 'dart:io';

import 'package:comunidad_universitaria/core/services/app_error_handler.dart';
import 'package:comunidad_universitaria/core/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('AppErrorHandler', () {
    test('traduce PostgrestException 23503 sin exponer tabla ni constraint', () {
      const exception = PostgrestException(
        message:
            'insert or update on table "student_groups" violates foreign key constraint "student_groups_carrera_catalogo_fkey"',
        code: '23503',
        details: 'Key (carrera)=(08_todas) is not present in table "carreras".',
      );

      final result = AppErrorHandler.handle(exception);

      expect(result.title, 'Selección no válida');
      expect(result.message, isNotEmpty);
      expect(result.message, isNot(contains('student_groups')));
      expect(
        result.message,
        isNot(contains('student_groups_carrera_catalogo_fkey')),
      );
      expect(result.message, isNot(contains('carreras')));
      expect(result.message, isNot(contains('08_todas')));
    });

    test('traduce PostgrestException 23505, 23502, 22P02, 42501 y desconocido', () {
      expect(
        AppErrorHandler.handle(
          const PostgrestException(message: 'dup', code: '23505'),
        ).title,
        'Registro duplicado',
      );
      expect(
        AppErrorHandler.handle(
          const PostgrestException(message: 'null', code: '23502'),
        ).title,
        'Campos incompletos',
      );
      expect(
        AppErrorHandler.handle(
          const PostgrestException(message: 'syntax', code: '22P02'),
        ).title,
        'Formato inválido',
      );
      expect(
        AppErrorHandler.handle(
          const PostgrestException(message: 'rls', code: '42501'),
        ).title,
        'Permisos insuficientes',
      );
      expect(
        AppErrorHandler.handle(
          const PostgrestException(message: 'other', code: '99999'),
        ).title,
        'Error al guardar',
      );
    });

    test('traduce AuthException, StorageUploadException, red, timeout y genéricos', () {
      expect(
        AppErrorHandler.handle(const AuthException('JWT expired')).title,
        'Sesión requerida',
      );

      final storageResult = AppErrorHandler.handle(
        StorageUploadException('La imagen supera el límite permitido.'),
      );
      expect(storageResult.title, 'Error al subir archivo');
      expect(storageResult.message, 'La imagen supera el límite permitido.');

      expect(
        AppErrorHandler.handle(const SocketException('Failed host lookup'))
            .title,
        'Sin conexión a internet',
      );

      expect(
        AppErrorHandler.handle(TimeoutException('timeout')).title,
        'Tiempo de espera agotado',
      );

      expect(
        AppErrorHandler.handle(ArgumentError('missing field')).title,
        'Datos inválidos',
      );

      expect(
        AppErrorHandler.handle(Exception('raw internal detail')).title,
        'Algo salió mal',
      );
    });
  });
}
