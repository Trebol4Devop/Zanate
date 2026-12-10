# Reporte de Rendimiento — Conclusión 1: Virtualización de Marketplace y Comentarios + Aislamiento de Input

- **Rama:** `perf/flutter-60fps-optimization` (creada desde `develop` en `91d77d8`)
- **Alcance (Hallazgos 1.1, 1.2, 1.3 y 2.2):**
  1. **Virtualización del feed principal de Marketplace** (`lib/features/marketplace/screens/marketplace_screen.dart`): migración de `SingleChildScrollView` + `Column` + `ListView.separated(shrinkWrap: true)` / `Wrap` a `CustomScrollView` con `SliverToBoxAdapter` y `SliverList.separated` (1 columna y filas `Row` virtualizadas en 2/3 columnas sin altura fija), además de memorizar `_cachedSortedListings` para evitar clonar y ordenar `_listings` en cada `build()`.
  2. **Virtualización de pantallas secundarias de Marketplace:**
     - `lib/features/marketplace/screens/store_profile_screen.dart`: `CustomScrollView` + `SliverGrid.builder`.
     - `lib/features/marketplace/screens/my_sales_screen.dart`: `CustomScrollView` + `SliverList.separated`.
     - `lib/features/marketplace/screens/saved_listings_screen.dart`: `CustomScrollView` + `SliverList.builder`.
     - `lib/features/marketplace/screens/product_detail_screen.dart`: `CustomScrollView` + `ListView.separated` horizontal para *Más productos de este vendedor* (`Bloque 5`) + `SliverGrid.builder` para *También te puede interesar* (`Bloque 6`).
  3. **Virtualización del árbol de comentarios del Foro** (`lib/features/forum/screens/post_detail_screen.dart` y `lib/features/forum/widgets/comment_item.dart`): aplanado iterativo del árbol en `_flatComments` (`depth` hasta 6) renderizado con `CustomScrollView` + `SliverList.builder` (`renderChildren: false`, `ValueKey(entry.comment.id)`).
  4. **Aislamiento de reconstrucciones al escribir comentarios** (`lib/features/forum/screens/post_detail_screen.dart`): eliminación de `onChanged: (_) => setState(() {})` en el `TextField` del compositor y uso de `ValueListenableBuilder<TextEditingValue>` únicamente alrededor del botón de envío.

---

## 1. Beneficios Técnicos y de Experiencia de Usuario

- **UI Thread (Hilo Principal):**
  - Se elimina el inflado y layout síncrono $O(N)$ de todas las tarjetas de Marketplace y de todo el árbol de comentarios al abrir cada pantalla: Flutter solo construye y mide los elementos visibles en el *viewport* (más el `cacheExtent`).
  - Se elimina el *input lag* al escribir comentarios en publicaciones con hilos largos: cada pulsación de tecla ya no marca *dirty* a `PostDetailScreen` ni reconstruye el listado completo de comentarios (`0` rebuilds de `PostDetailScreen` al teclear 50 caracteres).
  - En `MarketplaceScreen`, ordenar publicaciones por precio o popularidad dejó de ejecutarse en cada `build()`.
- **Raster Thread (GPU / Impeller):**
  - Se reducen drásticamente los picos de subida de capas y composición inicial (`total_max_ms` en `PostDetailScreen` baja de **336.94 ms** a **34.70 ms**, y el porcentaje de frames con *jank* > 16.67 ms cae de **89.08%** a **1.72%**).
- **Memoria RAM (Dispositivos Android de gama baja, 2–3 GB RAM):**
  - El consumo residente (`RSS`) medido en ejecución `--profile` cayó entre **24.5%** y **57.0%** en las pantallas bajo estrés (por ejemplo, de **285.56 MB** a **122.80 MB** en Marketplace con 200 publicaciones), reduciendo pausas del recolector de basura (GC) y el riesgo de terminación por OOM.
- **I/O Thread y Red:**
  - En producción con imágenes reales, la virtualización evita disparar descargas y decodificaciones simultáneas para decenas o cientos de tarjetas y GIFs de comentarios que están fuera de pantalla.

---

## 2. Comparativa en Motor Real (`flutter run -d windows --profile`, Impeller)

> Medición realizada con `SchedulerBinding.instance.addTimingsCallback` (`FrameTiming`) y `ProcessInfo.currentRss`, ejecutando apertura de ruta + 54 pasos de scroll programático (y 50 pulsaciones incrementales en el compositor de `PostDetailScreen`).

| Escenario (Motor Real `--profile`) | Métrica | ANTES (Baseline) | DESPUÉS (Virtualizado) | Mejora |
| :--- | :--- | ---: | ---: | ---: |
| **Marketplace (200 ítems)** | `build_avg_ms` | 64.143 ms | **6.499 ms** | **-89.9%** (9.9×) |
| | `build_p50_ms` | 55.699 ms | **1.328 ms** | **-97.6%** (41.9×) |
| | `build_p95_ms` | 67.367 ms | **15.655 ms** | **-76.8%** |
| | `build_max_ms` | 945.043 ms | **142.215 ms** | **-85.0%** |
| | `total_p95_ms` | 1,867.911 ms | **363.340 ms** | **-80.5%** |
| | `jank > 16.67 ms` | 93.22% | **74.58%** | **-18.64 pts** |
| | Memoria `RSS` | 285.56 MB | **122.80 MB** | **-57.0%** (-162.8 MB) |
| **PostDetail (180 coment. + 50 teclas)** | `build_avg_ms` | 30.093 ms | **2.240 ms** | **-92.6%** (13.4×) |
| | `build_p50_ms` | 14.707 ms | **2.115 ms** | **-85.6%** |
| | `build_p95_ms` | 54.888 ms | **3.674 ms** | **-93.3%** (14.9×) |
| | `build_max_ms` | 324.959 ms | **23.033 ms** | **-92.9%** |
| | `total_avg_ms` | 41.011 ms | **8.474 ms** | **-79.3%** |
| | `total_p95_ms` | 96.703 ms | **12.107 ms** | **-87.5%** |
| | `total_max_ms` | 336.940 ms | **34.704 ms** | **-89.7%** |
| | `jank > 16.67 ms` | 89.08% | **1.72%** | **-87.36 pts** |
| | Escritura 50 teclas | 3,000 ms | **834 ms** | **-72.2%** (3.6×) |
| | Memoria `RSS` | 201.91 MB | **124.86 MB** | **-38.2%** |
| **SavedListings (120 ítems)** | `build_avg_ms` | 6.867 ms | **1.255 ms** | **-81.7%** |
| | `build_max_ms` | 423.427 ms | **9.715 ms** | **-97.7%** (43.6×) |
| | `total_max_ms` | 427.741 ms | **58.062 ms** | **-86.4%** |
| | Memoria `RSS` | 199.32 MB | **122.18 MB** | **-38.7%** |
| **MySales (120 ítems)** | `build_max_ms` | 147.006 ms | **16.161 ms** | **-89.0%** |
| | `total_max_ms` | 167.046 ms | **26.435 ms** | **-84.2%** |
| | Memoria `RSS` | 161.32 MB | **121.84 MB** | **-24.5%** |
| **ProductDetail (40+40 ítems)** | `build_max_ms` | 118.070 ms | **22.630 ms** | **-80.8%** |
| | `total_p95_ms` | 21.681 ms | **9.108 ms** | **-58.0%** |
| | `jank > 16.67 ms` | 10.45% | **3.08%** | **-7.37 pts** |
| | Memoria `RSS` | 179.61 MB | **129.44 MB** | **-27.9%** |
| **StoreProfile (120 ítems)** | `build_avg_ms` | 2.205 ms | **1.547 ms** | **-29.8%** |
| | `build_max_ms` | 131.370 ms | **49.350 ms** | **-62.4%** |
| | Memoria `RSS` | 159.70 MB | **119.15 MB** | **-25.4%** |

> *Nota sobre `StoreProfile` en `--profile`:* Aunque `build_avg_ms`, `build_max_ms` (-62.4%) y `RSS` (-25.4%) mejoraron de forma clara, en la captura individual posterior se registró un pico puntual de `raster_max_ms` (737.4 ms) durante la compilación/calentamiento de shaders en el primer scroll de `SliverGrid` en Impeller; la Conclusión 3 (`RepaintBoundary` y optimización de capas) atacará específicamente el costo de rasterizado.

---

## 3. Comparativa en Pruebas de Estrés (`flutter test`)

Suite permanente: [`conclusion1_virtualization_stress_test.dart`](../../comunidad_universitaria/test/performance/conclusion1_virtualization_stress_test.dart) (7/7 escenarios en verde en **7 s** vs **56 s** antes).

| Escenario de Estrés | Widgets Montados ANTES | Widgets Montados DESPUÉS | Reducción Widgets | Tiempo Montaje ANTES -> DESPUÉS |
| :--- | ---: | ---: | ---: | ---: |
| **S1: Marketplace Móvil (200 ítems)** | 200 cards | **0** inicial / **3** tras scroll | **-98.5%** | 9,612 ms -> **1,736 ms** (-81.9%) |
| **S2: Marketplace Desktop (200 ítems)** | 200 cards | **2** cards | **-99.0%** | 5,650 ms -> **483 ms** (-91.5%) |
| **S3: StoreProfile (120 ítems)** | 120 ítems | **4** ítems | **-96.7%** | 865 ms -> **159 ms** (-81.6%) |
| **S4: MySales (120 ítems)** | 120 filas | **1** fila | **-99.2%** | 1,746 ms -> **151 ms** (-91.4%) |
| **S5: SavedListings (120 ítems)** | 120 cards | **2** cards | **-98.3%** | 2,587 ms -> **138 ms** (-94.7%) |
| **S6: ProductDetail (40+40 ítems)** | 82 ítems | **7** ítems | **-91.5%** | 563 ms -> **302 ms** (-46.4%) |
| **S7: PostDetail (180 comentarios)** | 180 comentarios | **6** comentarios | **-96.7%** | 2,224 ms -> **280 ms** (-87.4%) |

### Impacto específico del aislamiento de input (S7 — 50 pulsaciones de tecla en `PostDetailScreen`)

| Métrica durante escritura (50 teclas) | ANTES | DESPUÉS | Reducción |
| :--- | ---: | ---: | ---: |
| Tiempo total de escritura (test) | 25,128 ms | **930 ms** | **-96.3%** (27.0× más rápido) |
| Rebuilds de `PostDetailScreen` | 50 | **0** | **-100%** |
| Rebuilds de `CommentItemWidget` | 9,000 | **8*** | **-99.91%** |
| Rebuilds totales de `Element` | 528,855 | **4,330** | **-99.18%** |

*\*Las 8 reconstrucciones de `CommentItemWidget` ocurren una sola vez cuando el `TextField` pasa de 1 a 2 líneas (~carácter 47) y `SliverList` ajusta el área visible del viewport.*

---

## 4. Gráficas Comparativas (ANTES vs DESPUÉS)

### 4.1 Widgets inflados simultáneamente en memoria

```mermaid
xychart-beta
    title "Widgets montados simultaneamente (ANTES vs DESPUES)"
    x-axis ["Mkt Movil (200)", "Mkt PC (200)", "Store (120)", "MySales (120)", "Saved (120)", "Detail (80)", "Comments (180)"]
    y-axis "Cantidad de widgets montados" 0 --> 210
    bar [200, 200, 120, 120, 120, 82, 180]
    bar [3, 2, 4, 1, 2, 7, 6]
```

### 4.2 Tiempo promedio de Build por Frame (`flutter run --profile`, ms)

```mermaid
xychart-beta
    title "Tiempo promedio de build por frame en Impeller (ms - menor es mejor)"
    x-axis ["Marketplace 200", "PostDetail 180", "SavedListings 120", "MySales 120", "ProductDetail 80", "StoreProfile 120"]
    y-axis "Milisegundos (ms)" 0 --> 70
    bar [64.14, 30.09, 6.87, 3.23, 2.81, 2.21]
    bar [6.50, 2.24, 1.26, 2.05, 1.19, 1.55]
```

### 4.3 Consumo de Memoria Residente (`RSS` en MB)

```mermaid
xychart-beta
    title "Memoria RSS en flutter run --profile (MB - menor es mejor)"
    x-axis ["Marketplace 200", "PostDetail 180", "SavedListings 120", "ProductDetail 80", "MySales 120", "StoreProfile 120"]
    y-axis "Megabytes (MB)" 0 --> 300
    bar [285.56, 201.91, 199.32, 179.61, 161.32, 159.70]
    bar [122.80, 124.86, 122.18, 129.44, 121.84, 119.15]
```

### 4.4 Porcentaje de Jank (>16.67 ms / 60 FPS) en `PostDetailScreen` y escritura de 50 teclas

```mermaid
xychart-beta
    title "PostDetailScreen: % Jank >16.67ms y Tiempo de Tecleo (s)"
    x-axis ["Jank >16.67ms (%)", "Typing 50 teclas Test (s)", "Typing 50 teclas Profile (s)"]
    y-axis "Valor" 0 --> 95
    bar [89.08, 25.13, 3.00]
    bar [1.72, 0.93, 0.83]
```

### Resumen Visual Rápido (Barras ASCII)

```text
Widgets inflados (Marketplace 200 items, desktop):
  ANTES   |████████████████████████████████████████| 200 cards
  DESPUÉS |▌                                       | 2 cards (-99.0%)

Build p50 Marketplace 200 items (--profile):
  ANTES   |████████████████████████████████████████| 55.70 ms
  DESPUÉS |█                                       | 1.33 ms (-97.6%)

Jank > 16.67 ms en PostDetail 180 comentarios (--profile):
  ANTES   |████████████████████████████████████    | 89.08%
  DESPUÉS |█                                       | 1.72% (-87.36 pts)

Rebuilds de comentarios al teclear 50 caracteres (test):
  ANTES   |████████████████████████████████████████| 9,000 (25,128 ms)
  DESPUÉS |▏                                       | 8     (930 ms, -99.91%)

Memoria RSS en Marketplace 200 items (--profile):
  ANTES   |████████████████████████████████████████| 285.56 MB
  DESPUÉS |█████████████████                       | 122.80 MB (-57.0%)
```
