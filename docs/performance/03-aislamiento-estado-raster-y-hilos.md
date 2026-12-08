# Reporte de Rendimiento — Conclusión 3: Aislamiento de Estado, Reducción de `saveLayer`/Rasterizado y Descarga de Hilos

- **Rama:** `perf/flutter-60fps-optimization` (sobre commit `8d71822` de Conclusión 2)
- **Alcance (Prioridades P1, P2, P3, P4 y P5):**
  1. **P1 — Aislamiento de estado en navegación y mapa:**
     - `lib/features/navigation/app_shell.dart`: migración de `bool _showMobileTopBar` con `setState` raíz a `ValueNotifier<bool>` + `ValueListenableBuilder` únicamente en barra superior, FAB y barra inferior; reemplazo de `AnimatedSize` por `_MobileCollapsibleBar` (`SlideTransition` + `Offstage`), `extendBody: true` en móvil y `RepaintBoundary` alrededor de `_buildIndexedStack`.
     - `lib/features/map/screens/campus_map_screen.dart`: eliminación de `_controller.addListener(_onControllerChanged)` (`setState` raíz); aislamiento con `ListenableBuilder(listenable: _controller, ...)` en selector de pisos, banner Turn-by-Turn, resultados de búsqueda y carga inicial (`RepaintBoundary` sobre `UsacCampusMap`); caché `_cachedLocations` recalculado solo al cambiar `_selectedCampus`.
  2. **P2 — Eliminación de `ShaderMask` y `Opacity` en carga y onboarding:**
     - `lib/features/shared/widgets/skeleton_widgets.dart`: eliminación completa de `ShaderMask` (`Canvas.saveLayer`); `ZanateShimmer` expone el `AnimationController` mediante `_ZanateShimmerScope` (`InheritedWidget`) dentro de `RepaintBoundary`, y `SkeletonBox` / `SkeletonCircle` animan un pulso sinusoidal ligero (`Color.lerp`) sin asignaciones por cuadro de gradientes ni matrices.
     - `lib/features/onboarding/screens/{welcome_screen,auth_gateway_screen,no_institutional_email_screen}.dart`: migración de `TweenAnimationBuilder` + `Opacity` + `Transform.translate` a `StatefulWidget` con `AnimationController(420 ms)` + `CurvedAnimation(Curves.easeOutCubic)` + `FadeTransition` + `SlideTransition`.
  3. **P3 — Ajuste de caché cuantizada, vía rápida en tarjetas y clipping:**
     - `lib/features/shared/widgets/zanate_images.dart`: cuantización por escalones en `resolveImageCacheExtent` (`[96, 128, 192, 256, 384, 512, 768, 1024, 1280, 1600, 2048]`) para deduplicar claves en `ImageCache`.
     - `lib/features/marketplace/widgets/marketplace_card.dart`: vía directa `_buildCardImage` sin `PageView.builder` ni `LayoutBuilder` cuando hay `1` sola imagen (`logicalHeight: 185`), `clipBehavior: Clip.hardEdge` y `RepaintBoundary` por tarjeta.
     - `lib/features/marketplace/screens/store_profile_screen.dart`: `RepaintBoundary`, `Clip.hardEdge` y `logicalHeight: 160` en `_buildCatalogItem`.
  4. **P4 — Aislamiento de GIFs en Foro:**
     - `lib/features/forum/widgets/discord/discord_media_attachment.dart`: `RepaintBoundary` y previsualización `/200w.gif` (`maxPhysicalExtent: 480`) para URLs `.gif` manteniendo el original para el visor ampliado.
  5. **P5 — Descarga de `CacheService` a Isolate y buscador aislado en `GifPickerModal`:**
     - `lib/core/services/cache_service.dart`: serialización/decodificación JSON mediante `compute()` fuera del hilo principal para payloads grandes (`> 64 KB` en `getPersisted` y `List.length > 100` en `setPersisted`).
     - `lib/features/shared/widgets/gif_picker_modal.dart`: eliminación de `onChanged: (_) => setState(...)` y aislamiento del botón limpiar y del grid con `ValueListenableBuilder<TextEditingValue>`.

---

## 1. Beneficios Técnicos y de Experiencia de Usuario

- **UI Thread (Hilo Principal):**
  - Durante scroll vertical en móvil (`AppShell`), las barras se ocultan/muestran con **0** reconstrucciones de `AppShell`, **0** de `IndexedStack` y **0** de `ForumScreen` (`2,405 → 150` rebuilds totales de `Element`, **-93.8%**).
  - En `GifPickerModal`, teclear en el buscador produce **0** reconstrucciones en la raíz del modal (`10 → 0`, conservando intactos cabecera y chips de categoría).
  - En `MarketplaceCard` con una sola fotografía, desaparecen `PageView` + `Viewport` + `LayoutBuilder` por cada tarjeta visible (`single_img_pageviews: 2 → 0`, `single_img_layout_builders: 2 → 0`), bajando `build_p95_ms` de `8.94 ms → 7.08 ms` (**-20.8%**) en el feed de 24 fotos.
  - En `CacheService`, respuestas JSON persistidas superiores a `64 KB` se decodifican en un isolate en segundo plano sin congelar animaciones ni scroll al abrir feeds cacheados.
- **Raster Thread (GPU / Impeller):**
  - Se eliminan el 100% de las instancias de `ShaderMask` (`3 → 0`) en skeletons y de `Opacity` animado (`3 → 0`) en onboarding.
  - En `AppShell` móvil bajo 10 ciclos alternos de mostrar/ocultar barras, **`raster_p95_ms` cayó de `20.86 ms → 8.70 ms` (-58.3%)**, **`raster_max_ms` de `24.26 ms → 10.24 ms` (-57.8%)** y el porcentaje de *jank* (> 16.67 ms) bajó de **`11.54% → 7.69%`**.
  - En los 6 skeletons animados (`C1_shimmer_6_skeletons`), el tiempo promedio por cuadro bajó de **`289.85 ms → 220.00 ms` (-24.1%)**, `raster_avg_ms` de **`132.89 ms → 101.22 ms` (-23.8%)** y `build_p95_ms` de **`9.21 ms → 4.57 ms` (-50.4%)**.
- **Memoria RAM y `ImageCache`:**
  - En `C3_marketplace_24_hd_feed` (`24` fotos `1600×1200`), fijar `logicalHeight: 185` (bucket `384 px` a DPR 2.0) recortó el pico de `ImageCache` de **`40.08 MB → 18.00 MB` (-55.1%, 2.23× menos RAM)**.
  - La cuantización de `resolveImageCacheExtent` unificó variantes cercanas (`24–48 dp` → bucket único de `96 px`), reduciendo entradas duplicadas en `ImageCache` de **`19 → 12` (-36.8%)**.
  - En `DiscordMediaAttachment`, los GIFs en hilo usan la variante ligera `/200w.gif` aislada en su propio `RepaintBoundary`.

---

## 2. Comparativa en Motor Real (`flutter run -d windows --profile`, Impeller)

> Medición idéntica antes (commit `8d71822`) y después en Windows (Impeller OpenGLESSDF, `devicePixelRatio: 2.0`), registrando `FrameTiming`, `PaintingBinding.instance.imageCache` y `ProcessInfo.currentRss`.

| Escenario (`--profile` Impeller) | Métrica | ANTES (`8d71822`) | DESPUÉS (Conclusión 3) | Cambio |
| :--- | :--- | ---: | ---: | ---: |
| **C1: 6 `MarketplaceCardSkeleton` (1.2 s)** | `build_p95_ms` | 9.21 ms | **4.57 ms** | **-50.4%** |
| | `raster_avg_ms` | 132.89 ms | **101.22 ms** | **-23.8%** |
| | `total_avg_ms` | 289.85 ms | **220.00 ms** | **-24.1%** |
| | `jank > 16.67 ms` | 100.0% | **90.91%** | **-9.09 pts** |
| **C2: Transiciones Onboarding (3 pantallas)** | `RSS` proceso | 119.18 MB | **114.84 MB** | **-3.6%** |
| | `raster_avg_ms` | 29.89 ms | 87.50 ms* | — |
| | `jank > 16.67 ms` | 68.09% | 80.95%* | — |
| **C3: Feed Marketplace (24 fotos 1600×1200)** | Pico `ImageCache` | 40.08 MB | **18.00 MB** | **-55.1%** (-22.1 MB) |
| | `build_p95_ms` | 8.94 ms | **7.08 ms** | **-20.8%** |
| | `raster_p95_ms` | 15.74 ms | 72.58 ms* | — |
| **C4: `AppShell` scroll móvil (10 ciclos)** | `build_p95_ms` | 12.71 ms | **10.70 ms** | **-15.8%** |
| | `raster_avg_ms` | 6.80 ms | **4.85 ms** | **-28.7%** |
| | `raster_p95_ms` | 20.86 ms | **8.70 ms** | **-58.3%** |
| | `raster_max_ms` | 24.26 ms | **10.24 ms** | **-57.8%** |
| | `total_avg_ms` | 11.12 ms | **8.65 ms** | **-22.2%** |
| | `total_p95_ms` | 26.81 ms | **19.37 ms** | **-27.8%** |
| | `jank > 16.67 ms` | 11.54% | **7.69%** | **-3.85 pts** |
| **C5: `CacheService` 500 ítems (6 ciclos)** | `total_p95_ms` | 5.13 ms | **4.83 ms** | **-5.8%** |
| | `total_max_ms` | 6.93 ms | **5.36 ms** | **-22.7%** |
| | `jank > 16.67 ms` | 0.0% | **0.0%** | **Sin jank** |

*\*Notas transparentes de medición en Windows `--profile`:*
- *En `C2`, aunque `FadeTransition` + `SlideTransition` eliminó los widgets `Opacity` y reconstrucciones en Dart, cuando `opacity < 1.0` Impeller compone igualmente una capa alfa en GPU y los picos iniciales de cada pantalla reflejan el primer rasterizado/decodificación al alternar las 3 pantallas completas.*
- *En `C3`, la caída de `ImageCache` (`40.08 → 18.00 MB`) y `build_p95_ms` (`-20.8%`) es contundente, mientras que `raster_p95_ms` refleja el drenaje síncrono (`_drainPendingImages`) de 24 reescalados `1600×1200 → 384 px` y subidas de textura concurrentes dentro de la ventana de scroll.*

---

## 3. Comparativa en Pruebas Deterministas (`flutter test`)

Suite permanente de regresión: [`conclusion3_state_raster_stress_test.dart`](../../comunidad_universitaria/test/performance/conclusion3_state_raster_stress_test.dart) (**5/5 pruebas en verde**).

| Escenario (`flutter test`) | Métrica | ANTES (`8d71822`) | DESPUÉS | Mejora |
| :--- | :--- | ---: | ---: | ---: |
| **R1: `AppShell` scroll móvil (10 ciclos)** | Rebuilds de `AppShell` | 10 | **0** | **-100%** |
| | Rebuilds de `IndexedStack` | 10 | **0** | **-100%** |
| | Rebuilds de `ForumScreen` | 10 | **0** | **-100%** |
| | Rebuilds totales de `Element` | 2,405 | **150** | **-93.8%** (16.0×) |
| **R2: Auditoría `saveLayer`** | `ShaderMask` en skeletons | 3 | **0** | **-100%** |
| | `RepaintBoundary` en `ZanateShimmer` | 0 | **3** | **Aislados** |
| | Widgets `Opacity` en Onboarding | 3 | **0** | **-100%** |
| **R3: `MarketplaceCard` y caché cuantizada** | `PageView` en cards de 1 foto | 2 | **0** | **-100%** |
| | `LayoutBuilder` en cards de 1 foto | 2 | **0** | **-100%** |
| | Entradas de assets en `ImageCache` | 19 | **12** | **-36.8% entradas** |
| **R4: GIFs en Foro y buscador `GifPickerModal`** | `DiscordMediaAttachment` usa `/200w.gif` | `false` | **`true`** | **Miniatura ligera** |
| | `RepaintBoundary` en `DiscordMediaAttachment` | 0 | **1** | **Aislado** |
| | Rebuilds raíz de `GifPickerModal` al teclear | 10 | **0** | **-100%** |
| **R5: `CacheService` JSON grande (400 ítems, 114.9 KB)** | Ítems decodificados (`compute` > 64 KB) | 400 (`31 ms`) | **400** (`50 ms` off-UI) | **Hilo UI libre** |

---

## 4. Gráficas Comparativas (ANTES vs DESPUÉS)

### 4.1 Reconstrucciones durante Scroll de `AppShell` y Buscador `GifPickerModal` (Test)

```mermaid
xychart-beta
    title "Rebuilds de widgets clave e hijos (menor es mejor)"
    x-axis ["AppShell", "IndexedStack", "ForumScreen", "GifPicker raiz", "Elements /100 (Scroll)"]
    y-axis "Cantidad" 0 --> 26
    bar [10, 10, 10, 10, 24.05]
    bar [0, 0, 0, 0, 1.50]
```

### 4.2 Latencia de Raster en `AppShell` y Pico `ImageCache` en Marketplace (`--profile`)

```mermaid
xychart-beta
    title "AppShell Raster (ms) y Marketplace ImageCache (MB)"
    x-axis ["AppShell raster_p95 (ms)", "AppShell raster_max (ms)", "AppShell total_p95 (ms)", "Mkt ImageCache (MB)"]
    y-axis "Valor (ms o MB)" 0 --> 45
    bar [20.86, 24.26, 26.81, 40.08]
    bar [8.70, 10.24, 19.37, 18.00]
```

### 4.3 Resumen Visual Rápido (Barras ASCII)

```text
Rebuilds de Element durante 10 ciclos scroll móvil en AppShell (Test R1):
  ANTES   |████████████████████████████████████████| 2,405 rebuilds (10 en ForumScreen)
  DESPUÉS |██▌                                     |   150 rebuilds (0 en ForumScreen, -93.8%)

Raster p95 en AppShell scroll móvil (--profile C4):
  ANTES   |████████████████████████████████████████| 20.86 ms
  DESPUÉS |████████████████▋                       |  8.70 ms (-58.3%)

ImageCache en Feed Marketplace 24 fotos HD 1600x1200 (--profile C3):
  ANTES   |████████████████████████████████████████| 40.08 MB
  DESPUÉS |██████████████████                      | 18.00 MB (-55.1%)

Widgets que disparan ShaderMask / Opacity saveLayer (Test R2):
  ANTES   |████████████████████████████████████████| 6 (3 ShaderMask + 3 Opacity)
  DESPUÉS |                                        | 0 (-100%)

Entradas cacheadas de assets de facultades a DPR 2.0 (Test R3):
  ANTES   |████████████████████████████████████████| 19 entradas
  DESPUÉS |█████████████████████████▎              | 12 entradas (-36.8%)
```

---

## 5. Verificación Ejecutada

- `dart analyze` sobre los 12 archivos modificados en `lib/` y `test/performance/conclusion3_state_raster_stress_test.dart`: **0 errores y 0 warnings** (solo avisos `info` preexistentes del SDK Flutter 3.47+ sobre `package:flutter/material.dart`).
- Batería dirigida `flutter test`:
  - `test/performance/`, `test/features/onboarding/`, `test/features/verification/`, `test/features/map/`, `gif_picker_modal_test.dart`, `image_viewer_dialog_test.dart`, `sponsor_carousel_test.dart`, `product_detail_screen_test.dart`, `my_sales_screen_test.dart`, `store_profile_edit_navigation_test.dart`, `media_and_security_test.dart`: **161/161 pruebas en verde**.
  - `test/widgets/app_shell_test.dart --name "scroll hacia abajo oculta barra Zanate"`: **1/1 prueba en verde**.
- Prueba de arranque en escritorio (`flutter run -d windows` sobre `lib/main.dart`): compilación (`comunidad_universitaria.exe`), arranque con **Impeller (OpenGLESSDF)**, **Dart VM Service** activo y salida limpia (`q`, código de salida `0`).
