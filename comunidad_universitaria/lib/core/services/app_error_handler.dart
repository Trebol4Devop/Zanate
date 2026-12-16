import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'storage_service.dart';

/// Representación amigable y segura de un error para mostrar en la UI.
/// Nunca expone nombres de tablas, columnas, constraints ni stack traces.
class FriendlyError {
  final String title;
  final String message;

  const FriendlyError({
    required this.title,
    required this.message,
  });
}

/// Centraliza la traducción de excepciones a mensajes seguros para el usuario
/// y registra los detalles técnicos únicamente en modo debug (`kDebugMode`).
class AppErrorHandler {
  AppErrorHandler._();

  static FriendlyError handle(
    Object error, [
    StackTrace? stackTrace,
    String? context,
  ]) {
    _logTechnicalDetails(error, stackTrace, context);

    if (error is PostgrestException) {
      return _mapPostgrestError(error);
    }

    if (error is AuthException) {
      return const FriendlyError(
        title: 'Sesión requerida',
        message:
            'Tu sesión no es válida o expiró. Inicia sesión nuevamente e inténtalo de nuevo.',
      );
    }

    if (error is StorageUploadException) {
      return FriendlyError(
        title: 'Error al subir archivo',
        message: error.message,
      );
    }

    if (error is SocketException || error is http.ClientException) {
      return const FriendlyError(
        title: 'Sin conexión a internet',
        message:
            'No pudimos comunicarnos con el servidor. Verifica tu conexión e inténtalo nuevamente.',
      );
    }

    if (error is TimeoutException) {
      return const FriendlyError(
        title: 'Tiempo de espera agotado',
        message:
            'La operación tardó demasiado en responder. Inténtalo de nuevo en unos segundos.',
      );
    }

    if (error is ArgumentError || error is FormatException) {
      return const FriendlyError(
        title: 'Datos inválidos',
        message: 'Revisa los campos del formulario antes de continuar.',
      );
    }

    return const FriendlyError(
      title: 'Algo salió mal',
      message:
          'No pudimos completar tu solicitud en este momento. Inténtalo nuevamente.',
    );
  }

  static FriendlyError _mapPostgrestError(PostgrestException error) {
    switch (error.code) {
      case '23503':
        return const FriendlyError(
          title: 'Selección no válida',
          message:
              'Alguno de los datos seleccionados ya no está disponible. Actualiza tu selección e inténtalo de nuevo.',
        );
      case '23505':
        return const FriendlyError(
          title: 'Registro duplicado',
          message: 'Esta información ya fue registrada anteriormente.',
        );
      case '23502':
        return const FriendlyError(
          title: 'Campos incompletos',
          message: 'Faltan datos obligatorios para completar esta acción.',
        );
      case '22P02':
        return const FriendlyError(
          title: 'Formato inválido',
          message:
              'Algunos datos tienen un formato incorrecto. Revisa el formulario e inténtalo nuevamente.',
        );
      case '42501':
        return const FriendlyError(
          title: 'Permisos insuficientes',
          message:
              'No tienes permisos para realizar esta acción. Verifica que hayas iniciado sesión correctamente.',
        );
      default:
        return const FriendlyError(
          title: 'Error al guardar',
          message:
              'No pudimos procesar tu solicitud en el servidor. Inténtalo más tarde.',
        );
    }
  }

  static void _logTechnicalDetails(
    Object error,
    StackTrace? stackTrace,
    String? context,
  ) {
    if (!kDebugMode) return;

    final buffer = StringBuffer()
      ..writeln('══════════ [AppErrorHandler] ══════════');
    if (context != null && context.isNotEmpty) {
      buffer.writeln('Context: $context');
    }
    buffer.writeln('Type: ${error.runtimeType}');

    if (error is PostgrestException) {
      buffer
        ..writeln('Code: ${error.code}')
        ..writeln('Message: ${error.message}')
        ..writeln('Details: ${error.details}')
        ..writeln('Hint: ${error.hint}');
    } else if (error is AuthException) {
      buffer
        ..writeln('StatusCode: ${error.statusCode}')
        ..writeln('Message: ${error.message}');
    } else {
      buffer.writeln('Error: $error');
    }

    if (stackTrace != null) {
      buffer.writeln('StackTrace:\n$stackTrace');
    }
    buffer.writeln('═══════════════════════════════════════');

    debugPrint(buffer.toString());
  }
}
