# Actualización a Flutter 3.50.1 y Dart 3.14.0

**Fecha:** 30 de noviembre de 2026  
**Alcance:** SDK local, restricción de Dart en `pubspec.yaml` y workflow de despliegue web en Cloudflare Pages.

## 1. Resumen de cambios realizados

| Componente | Versión anterior | Versión actualizada | Archivo |
| --- | --- | --- | --- |
| Flutter SDK (local) | `3.47.0` (`stable`) | `3.50.1` (`stable`) | `C:\src\flutter` |
| Dart SDK (local) | `3.13.0` | `3.14.0` | `C:\src\flutter` |
| Restricción `environment.sdk` | `^3.12.2` | `^3.14.0` | [`comunidad_universitaria/pubspec.yaml`](../comunidad_universitaria/pubspec.yaml) |
| CI/CD Cloudflare Pages | `3.47.4` | `3.50.1` | [`.github/workflows/deploy-cloudflare-pages.yml`](../.github/workflows/deploy-cloudflare-pages.yml) |
| CI/CD Tests (`flutter-tests.yml`) | `channel: 'stable'` | `channel: 'stable'` (`3.50.1`) | [`.github/workflows/flutter-tests.yml`](../.github/workflows/flutter-tests.yml) |

## 2. Beneficios de la actualización

1. **Mejor rendimiento Web y WebAssembly (Wasm) para Cloudflare Pages**
   - Optimizaciones significativas de Wasm en Safari y Firefox, junto con layout de texto nativo del navegador.
   - Dart 3.14.0 habilita instrucciones **SIMD de 128 bits en hardware** para Wasm, acelerando cargas de cálculo y procesamiento en web.
   - Nuevas opciones de compilación web como `--web-content-hash` para *cache-busting* de assets y mejoras en latencia de arranque en frío (*cold-start*).
   - El *Wasm dry run* del proyecto ya se completa satisfactoriamente en esta versión.

2. **Alineación total entre entorno local, pruebas y producción**
   - Antes de esta actualización convivían `3.47.0` (local), `3.47.4` (deploy web) y `stable` (tests en CI). Ahora todo el flujo comparte la misma versión **3.50.1**.

3. **Herramienta `dart migrate` (Dart 3.14.0)**
   - Facilita futuras actualizaciones de SDK y dependencias automatizando cambios en `pubspec.yaml` y aplicando reglas de `dart fix` paso a paso.

4. **Interoperabilidad nativa directa estable (`FFIgen` / `JNIgen`)**
   - Las llamadas directas síncronas o desde *isolates* hacia Objective-C (iOS/macOS) y Java/Kotlin (Android) alcanzan estabilidad de producción, reduciendo la sobrecarga de *Platform Channels* en plugins nativos.

5. **Visibilidad temprana de la modularización de UI (`material_ui` / `cupertino_ui`)**
   - Flutter 3.50 marca `package:flutter/material.dart` como deprecado en favor del paquete independiente `package:material_ui/material_ui.dart` (con soporte de migración mediante `dart fix` y `MaterialUiCompatibilityBridge`), permitiendo planificar esa transición de forma ordenada.

## 3. Verificación de impacto en la aplicación

Se ejecutaron las validaciones estándar del proyecto tras actualizar el SDK, ejecutar `flutter pub get` y corregir un error de sintaxis preexistente en [`no_institutional_email_screen.dart`](../comunidad_universitaria/lib/features/onboarding/screens/no_institutional_email_screen.dart):

- **`flutter pub get`**: Resolución exitosa de todas las dependencias sin conflictos de versiones.
- **`flutter analyze --no-fatal-infos`**:
  - **0 errores y 0 advertencias** (código de salida `0`).
  - Se reportan **121 avisos `info`** (`deprecated_member_use`) por la nueva deprecación de `package:flutter/material.dart` en favor de `package:material_ui/material_ui.dart`.
- **`flutter test`**:
  - Las **38 pruebas de `test/features/onboarding/`** pasaron en su totalidad tras corregir `no_institutional_email_screen.dart`.
  - En la ejecución previa de toda la suite pasaron **367 pruebas**, con 2 fallas de aserciones previas en [`forum_service_test.dart`](../comunidad_universitaria/test/services/forum_service_test.dart) (esperaba `'Estudiante Usac'` / `'Compañero'` y recibió alias generados).
- **`flutter build web --release`**:
  - **Compilación exitosa** (`√ Built build\web`) y **Wasm dry run** aprobado.

## 4. Recomendaciones siguientes

1. Revisar las 2 aserciones de alias en [`forum_service_test.dart`](../comunidad_universitaria/test/services/forum_service_test.dart) (ajenas a Flutter 3.50.1).
2. Evaluar en un PR separado la migración de `package:flutter/material.dart` a `package:material_ui/material_ui.dart` usando `dart fix`.
3. Considerar habilitar `--wasm` en [`deploy-cloudflare-pages.yml`](../.github/workflows/deploy-cloudflare-pages.yml) una vez validado en navegadores objetivo.
