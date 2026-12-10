# Reporte de Rendimiento — Conclusión 2: Optimización de Resolución de Imágenes, Cache en RAM y Miniaturas GIF

- **Rama:** `perf/flutter-60fps-optimization` (sobre commit `564a2bc` de Conclusión 1)
- **Alcance (Aspecto 3 — Gestión, Decodificación y Resolución de Imágenes):**
  1. **Utilidad compartida de decodificación dimensionada (`lib/features/shared/widgets/zanate_images.dart`):**
     - `resolveImageCacheExtent(BuildContext, logicalExtent, {maxPhysicalExtent = 1600})`: calcula `cacheWidth` / `cacheHeight` como `(logicalExtent * devicePixelRatio).round()` evitando decodificar en 1× o en resoluciones nativas gigantes.
     - `ZanateNetworkImage`: envoltorio directo sobre `Image.network` que deduce dimensiones lógicas explícitas o usa `LayoutBuilder` para adaptar `cacheWidth` / `cacheHeight` al ancho real del contenedor (conservando un único eje para evitar distorsiones de relación de aspecto).
     - `zanateResizedNetworkProvider(...)`: envuelve `NetworkImage` con `ResizeImage.resizeIfNeeded` para `DecorationImage` (p. ej. banner de tienda).
     - `giphyPreviewUrl(String)`: transforma URLs completas `/giphy.gif` a `/200w.gif` únicamente en vistas previas (manteniendo intacta la URL original emitida al seleccionar/enviar).
  2. **Imágenes de red (`Image.network` / `NetworkImage`):** migración en 12 archivos (`marketplace_card.dart`, `marketplace_screen.dart`, `sponsor_carousel.dart`, `my_sales_screen.dart`, `product_detail_screen.dart`, `store_profile_screen.dart`, `discord_media_attachment.dart`, `group_card.dart`, `post_detail_screen.dart`, `create_post_dialog.dart`, `gif_picker_modal.dart`, `image_viewer_dialog.dart`), incluyendo caché local `final filteredGifs = _filteredGifs;` en `GifPickerModal`.
  3. **Logos y emblemas locales (`Image.asset`):** adición de `cacheWidth: resolveImageCacheExtent(...)` en 8 archivos (`app_shell.dart`, `forum_server_rail.dart`, `forum_channel_sidebar.dart`, `popular_servers_sidebar.dart`, `forum_carrera_picker_dialog.dart`, `auth_gateway_screen.dart`, `no_institutional_email_screen.dart`, `welcome_screen.dart`).
  4. **Capturas y previsualizaciones en memoria (`Image.memory`):** acotación mediante `cacheWidth` / `cacheHeight` en 5 archivos (`square_image_crop_dialog.dart`, `institutional_email_step.dart`, `create_post_dialog.dart`, `create_group_dialog.dart`, `create_listing_dialog.dart`).

---

## 1. Beneficios Técnicos y de Experiencia de Usuario

- **Memoria RAM y `ImageCache` (Dispositivos Android de gama baja, 2–3 GB RAM):**
  - Una foto de cámara local de `2400×1800` pasaba a ocupar **16.48 MB** sin comprimir (`RGBA_8888`) al previsualizarla en `SquareImageCropDialog`; ahora se decodifica a resolución de pantalla y baja a **1.37 MB** en pruebas DPR 2.0 (**-91.7%**) y **2.08 MB** en `--profile` (**-87.4%**).
  - Los 12+ logos de facultades y marca (`1179×1055`, `1738×362`, `1071×827`) mostrados en botones de `24–48 dp` consumían **6.60 MB** para 12 entradas en `ImageCache`; ahora ocupan **0.50 MB** para 19 entradas (**-92.4%**, **13.1× menos RAM**).
  - En el feed de Marketplace con 24 imágenes HD (`1600×1200`), anteriormente `ImageCache` saturaba su tope de **100 MiB** a la mitad del recorrido (**95.21 MB**, reteniendo solo **13 de 24** ítems y forzando expulsiones/re-decodificaciones continuas); tras el cambio las **24/24** imágenes permanecen en caché usando apenas **44.70 MB** (**-53.1%**).
- **I/O Thread y Códecs Nativos:**
  - `ResizeImage` instruye al decodificador nativo (`ui.instantiateImageCodecWithSize`) para escalar durante la decodificación, reduciendo la presión de asignaciones temporales en C++ y recortando el pico residente (`RSS`) del proceso entre **-15.8% (-25.7 MB)** y **-22.7% (-40.1 MB)**.
  - En `GifPickerModal`, previsualizar `/200w.gif` en lugar de los GIFs animados completos (`/giphy.gif`) evita descargar y almacenar decenas de cuadros HD en una grilla de 2 columnas.
- **Raster Thread (GPU / Impeller):**
  - Subir texturas más pequeñas a GPU disminuye la latencia pico al scrollear tarjetas nuevas (`raster_max_ms` en Marketplace baja de **512.87 ms** a **392.82 ms**, `-23.4%`, y el raster promedio en la pantalla de facultades/bienvenida pasa de **96.88 ms** a **53.75 ms**, `-44.5%`).
- **UI Thread:**
  - Al conservar `24/24` entradas en `ImageCache` sin expulsiones por límite de 100 MiB, al retroceder o hacer scroll inverso no se reinician decodificaciones ni saltos de estado visual.

---

## 2. Comparativa en Motor Real (`flutter run -d windows --profile`, Impeller)

> Medición ejecutada en Windows (Impeller OpenGLESSDF) con `devicePixelRatio: 2.0` sobre un servidor HTTP local que entrega fotografías JPEG reales de `1600×1200` (`239.7 KB`) y una foto en memoria de `2400×1800` (`538.4 KB`), registrando `PaintingBinding.instance.imageCache`, `ProcessInfo.currentRss` y `FrameTiming`.

| Escenario (`--profile` Impeller) | Métrica | ANTES | DESPUÉS | Mejora |
| :--- | :--- | ---: | ---: | ---: |
| **B1: Grid de facultades y marca** | `raster_avg_ms` | 96.88 ms | **53.75 ms** | **-44.5%** |
| | `raster_p95_ms` | 109.64 ms | **53.75 ms** | **-51.0%** |
| | `total_max_ms` | 948.10 ms | **890.37 ms** | **-6.1%** |
| | `RSS` proceso | 109.53 MB | 113.66 MB | +3.8%* |
| **B2: Feed Marketplace (24 fotos 1600×1200)** | Pico `ImageCache` | 95.21 MB | **44.70 MB** | **-53.1%** (-50.5 MB) |
| | Entradas retenidas en caché | 13 / 24 (evicción LRU) | **24 / 24 (sin evicción)** | **+84.6% cobertura** |
| | `RSS` proceso | 162.74 MB | **137.01 MB** | **-15.8%** (-25.7 MB) |
| | `raster_max_ms` | 512.87 ms | **392.82 ms** | **-23.4%** |
| **B3: Foro Discord Media (12 fotos 1600×1200)** | Pico `ImageCache` | 87.89 MB | **31.38 MB** | **-64.3%** (-56.5 MB) |
| | Entradas retenidas en caché | 12 / 12 | **12 / 12** | **-64.3% RAM/img** |
| | `RSS` proceso | 158.94 MB | **133.48 MB** | **-16.0%** (-25.5 MB) |
| **B4: Recorte cámara (`Image.memory` 2400×1800)** | Pico `ImageCache` | 16.48 MB | **2.08 MB** | **-87.4%** (7.9× menos) |
| | `RSS` proceso | 176.64 MB | **136.59 MB** | **-22.7%** (-40.1 MB) |
| | `build_p95_ms` | 5.13 ms | **4.86 ms** | **-5.3%** |
| | `raster_p95_ms` | 3.83 ms | **3.73 ms** | **-2.6%** |

*\*En `B1` (`--profile`), las inserciones asincrónicas de `ResizeImage` en `AssetBundle` aún estaban en curso en el primer frame (`cached_entries: 0`, `live_images: 20`), mientras que `I1_assets_dpr2` en `flutter test` esperó al drenaje completo del `imageCache` confirmando la caída de **6.60 MB → 0.50 MB** (`-92.4%`).*

---

## 3. Comparativa en Pruebas Deterministas (`flutter test`)

Suite permanente de regresión: [`conclusion2_image_resolution_stress_test.dart`](../../comunidad_universitaria/test/performance/conclusion2_image_resolution_stress_test.dart) (4/4 pruebas en verde).

| Escenario (`devicePixelRatio = 2.0`) | ANTES | DESPUÉS | Mejora |
| :--- | ---: | ---: | ---: |
| **I1: Assets de facultades y marca (`Image.asset`)** | `0 / 17` redimensionados<br>**6.60 MB** (12 entradas) | `17 / 17` redimensionados<br>**0.50 MB** (19 entradas) | **-92.4% RAM** (13.1×) |
| **I2: Foto cámara 2400×1800 en `SquareImageCropDialog`** | `0 / 1` redimensionada<br>**16.48 MB** (17,280,000 B) | `1 / 1` redimensionada<br>**1.37 MB** (1,438,668 B) | **-91.7% RAM** (12.0×) |
| **I3: Proveedores de red (`MarketplaceCard`, `SponsorCarousel`, `DiscordMediaAttachment`, `ImageViewerDialog`, `StoreProfileScreen`)** | `0 / 7` `Image` con `ResizeImage`<br>`0 / 1` banner `DecorationImage` con `ResizeImage` | **`7 / 7`** `Image` con `ResizeImage`<br>**`1 / 1`** banner con `ResizeImage` | **100% cobertura** |
| **I4: `GifPickerModal` (miniatura vs envío)** | `0 / 2` en `/200w.gif` (`2` `/giphy.gif`)<br>`0 / 2` con `ResizeImage` | **`2 / 2`** en `/200w.gif` (`0` `/giphy.gif`)<br>**`2 / 2`** con `ResizeImage`<br>Emite `.../giphy.gif` | **100% compatibilidad + miniatura 200w** |

---

## 4. Gráficas Comparativas (ANTES vs DESPUÉS)

### 4.1 Memoria RGBA en `ImageCache` (MB — menor es mejor)

```mermaid
xychart-beta
    title "Memoria ocupada en ImageCache (MB - menor es mejor)"
    x-axis ["Assets Fac. (Test)", "Foto 2400x1800 (Test)", "Feed 24 HD (Profile)", "Foro 12 HD (Profile)", "Crop 2400x1800 (Profile)"]
    y-axis "Megabytes (MB)" 0 --> 105
    bar [6.60, 16.48, 95.21, 87.89, 16.48]
    bar [0.50, 1.37, 44.70, 31.38, 2.08]
```

### 4.2 Consumo de Memoria Residente del Proceso (`RSS` en `--profile`, MB)

```mermaid
xychart-beta
    title "Memoria Residente RSS en Windows Impeller --profile (MB)"
    x-axis ["Feed 24 HD (Marketplace)", "Foro 12 HD (DiscordMedia)", "Preview 2400x1800 (Crop)"]
    y-axis "Megabytes (MB)" 0 --> 190
    bar [162.74, 158.94, 176.64]
    bar [137.01, 133.48, 136.59]
```

### 4.3 Resumen Visual Rápido (Barras ASCII)

```text
ImageCache — 12+ assets de facultades/marca a DPR 2.0 (Test I1):
  ANTES   |████████████████████████████████████████| 6.60 MB (12 entradas)
  DESPUÉS |███                                     | 0.50 MB (19 entradas, -92.4%)

ImageCache — Foto 2400x1800 en SquareImageCropDialog (Test I2):
  ANTES   |████████████████████████████████████████| 16.48 MB
  DESPUÉS |███▏                                    | 1.37 MB (-91.7%)

ImageCache — Feed Marketplace 24 fotos 1600x1200 (--profile B2):
  ANTES   |████████████████████████████████████████| 95.21 MB (solo 13/24 retenidas)
  DESPUÉS |██████████████████▊                     | 44.70 MB (24/24 retenidas, -53.1%)

ImageCache — Foro DiscordMedia 12 fotos 1600x1200 (--profile B3):
  ANTES   |████████████████████████████████████████| 87.89 MB
  DESPUÉS |██████████████▎                         | 31.38 MB (-64.3%)

Memoria RSS — Preview cámara 2400x1800 (--profile B4):
  ANTES   |████████████████████████████████████████| 176.64 MB
  DESPUÉS |██████████████████████████████▉         | 136.59 MB (-22.7% / -40.1 MB)
```

---

## 5. Verificación Ejecutada

- `dart analyze` sobre `zanate_images.dart`, `conclusion2_image_resolution_stress_test.dart` y todos los módulos modificados (`app_shell`, `marketplace`, `forum`, `groups`, `shared/widgets`, `onboarding`, `verification`): **0 errores y 0 warnings** (solo avisos `info` preexistentes del SDK Flutter 3.47+ sobre `package:flutter/material.dart`).
- Batería dirigida `flutter test` (`test/performance/`, `gif_picker_modal_test.dart`, `image_viewer_dialog_test.dart`, `sponsor_carousel_test.dart`, `product_detail_screen_test.dart`, `my_sales_screen_test.dart`, `store_profile_edit_navigation_test.dart`, `media_and_security_test.dart`, `test/widgets/dialogs/`, `test/features/onboarding/`, `test/features/verification/`): **153/153 pruebas en verde**.
- Prueba de arranque en escritorio (`flutter run -d windows` sobre `lib/main.dart`): compilación, inicialización con backend **Impeller (OpenGLESSDF)**, conexión de **Dart VM Service** y cierre limpio (`q`, código de salida `0`).
