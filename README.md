# Zanate

[![Licencia: MIT](https://img.shields.io/badge/Licencia-MIT-yellow.svg)](LICENSE)
[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Supabase](https://img.shields.io/badge/Supabase-Postgres%20%2B%20Auth%20%2B%20Edge-3ECF8E?logo=supabase&logoColor=white)](https://supabase.com)
[![Cloudflare Workers](https://img.shields.io/badge/Cloudflare-Workers%20%2B%20R2-F38020?logo=cloudflare&logoColor=white)](https://workers.cloudflare.com)

Plataforma estudiantil multiplataforma de código abierto para la comunidad universitaria de la **USAC**, desarrollada con **Flutter**, **Supabase** y **Cloudflare Workers / R2** bajo una arquitectura **Zero-PII** (sin almacenamiento de datos personales sensibles).

---

## Tabla de Contenidos

- [Características Principales](#características-principales)
- [Estructura del Repositorio](#estructura-del-repositorio)
- [Requisitos](#requisitos)
- [Inicio Local Seguro](#inicio-local-seguro)
- [Base de Datos y Migraciones](#base-de-datos-y-migraciones)
- [Pruebas y Verificaciones](#pruebas-y-verificaciones)
- [Autenticación y Almacenamiento](#autenticación-y-almacenamiento)
- [Documentación Técnica](#documentación-técnica)
- [Cómo Contribuir](#cómo-contribuir)
- [Seguridad y Licencia](#seguridad-y-licencia)

---

## Características Principales

- **Foro Estudiantil:** interfaz organizada por servidores (facultades/carreras) y canales temáticos, con soporte de publicaciones, comentarios, marcadores y búsqueda.
- **Grupos de Estudio:** directorio de grupos por facultad, carrera y curso con validación de enlaces y prevención de duplicados.
- **Mapa del Campus:** directorio interactivo de ubicaciones del campus universitario y enlaces de navegación.
- **Marketplace Estudiantil:** publicación y exploración de productos, tutorías y servicios estudiantiles con filtros, catálogo de tienda y favoritos.
- **Privacidad Zero-PII:** identidad basada en `alias` público y verificación institucional sin almacenar DPI/CUI, nombres legales ni texto OCR en tablas o almacenamiento local.

---

## Estructura del Repositorio

| Ruta | Descripción |
| :--- | :--- |
| `comunidad_universitaria/` | Aplicación cliente Flutter (Android, iOS, Web, Linux, Windows y macOS). |
| `supabase/migrations/` | Migraciones SQL activas aplicadas en orden al entorno local y remoto. |
| `supabase/seed.sql` | Catálogos iniciales y usuario de prueba E2E para desarrollo local. |
| `supabase/tests/` | Pruebas `pgTAP` de políticas RLS, triggers, RPCs y reglas de integridad. |
| `supabase/functions/` | Edge Functions de Supabase (`moderation-worker`, `send-push`). |
| `workers/` | Cloudflare Workers (`verification/`, `billing/`) y pruebas unitarias. |
| `scripts/` | Guardrails de CI (`check_sql_contracts.py`, `check_ecosystem_sync.py`), sincronización de migraciones y runners de pruebas. |
| `docs/` | ADRs, contratos del ecosistema (`SYNC_PROTOCOL.md`), guías UX y lineamientos técnicos. |
| `definition/` | Lineamientos de diseño, arquitectura y seguridad de Zanate. |

> **Nota sobre archivos de referencia:** `supabase/migrations_historical/` contiene historial archivado y `remote_public_snapshot.sql` es únicamente un snapshot de referencia del esquema (no debe ejecutarse ni usarse como migración).

---

## Requisitos

- **Flutter / Dart** compatible con el SDK declarado en [`comunidad_universitaria/pubspec.yaml`](comunidad_universitaria/pubspec.yaml).
- **Docker** (Docker Desktop o Docker Engine) en ejecución para levantar el stack local de Supabase.
- **Supabase CLI** para gestionar migraciones, base local y pruebas `pgTAP`.
- **Node.js / npm** (opcional, si trabajas en `workers/verification/` o `workers/billing/`).

---

## Inicio Local Seguro

### 1. Levantar Supabase local

Desde la raíz del repositorio:

```bash
supabase start
supabase status
```

`supabase status` mostrará tu URL local (normalmente `http://127.0.0.1:54321`) y la `anon` key local.

> **Importante:** `comunidad_universitaria/lib/core/config/supabase_config.dart` contiene valores predeterminados. Para desarrollo local, pasa explícitamente la URL y la `anon` key locales mediante `--dart-define`. La `anon` key es pública para clientes; **nunca** incluyas una `service_role` key en Flutter, en el repositorio ni en documentación.

### 2. Ejecutar la aplicación Flutter

Desde `comunidad_universitaria/`:

```bash
cd comunidad_universitaria
flutter pub get
flutter devices
flutter run -d chrome \
  --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
  --dart-define=SUPABASE_ANON_KEY=PEGA_AQUI_LA_ANON_KEY_LOCAL
```

Sustituye `chrome` por cualquier dispositivo listado en `flutter devices` (`linux`, `windows`, `macos`, o el ID de tu teléfono Android/iOS).

### Advertencia sobre `supabase db reset`

`supabase db reset` **elimina todos los datos de la base local**, reconstruye el esquema desde `supabase/migrations/` y vuelve a cargar `supabase/seed.sql` (incluyendo la cuenta local E2E `e2e@test.com` / `password123`). **Nunca** ejecutes `supabase db reset --linked`.

---

## Base de Datos y Migraciones

- Los cambios de esquema se agregan únicamente como nuevas migraciones versionadas:
  ```bash
  supabase migration new descripcion_del_cambio
  ```
- Nunca edites migraciones históricas ni el archivo `remote_public_snapshot.sql`.
- Zanate comparte la base de datos de Supabase (`project_ref = hfvsstkfqszpjrsrwhql`; el identificador histórico `jsdshvnkbrkwobfhdysh` está prohibido) con el panel administrativo hermano (`PEMTREE-admin`). Todo cambio de esquema o RPC debe mantener compatibilidad (*Expand-and-Contract*) y paridad 1:1 en `supabase/migrations/`.
- Antes de cualquier despliegue remoto, valida con:
  ```bash
  supabase db push --dry-run --project-ref hfvsstkfqszpjrsrwhql
  ```

---

## Pruebas y Verificaciones

### Flutter (desde `comunidad_universitaria/`)

```bash
flutter analyze
flutter test
```

Las pruebas E2E de integración están documentadas en [`comunidad_universitaria/integration_test/README.md`](comunidad_universitaria/integration_test/README.md) (con runner en `scripts/e2e/run_e2e.sh` para Bash/Linux).

### Base de datos y contratos (desde la raíz)

```bash
supabase test db --local
python3 scripts/ci/check_sql_contracts.py
python3 scripts/ci/check_ecosystem_sync.py
./scripts/sync-supabase-migrations.sh --check
```

---

## Autenticación y Almacenamiento

- **Autenticación:** la app utiliza acceso con **Google OAuth (PKCE)**; la primera autenticación crea el perfil automáticamente y opera bajo nivel **AAL1** (MFA/TOTP/AAL2 fueron retirados en el ADR-003).
- **Almacenamiento de imágenes:** `StorageService` utiliza `R2_WORKER_URL` para interactuar con el Worker de Cloudflare / R2 configurado. En desarrollo, ten presente si apuntas a un endpoint remoto antes de subir archivos de prueba.

---

## Documentación Técnica

- [Guía de Contribución](CONTRIBUTING.md)
- [Código de Conducta](CODE_OF_CONDUCT.md)
- [Política de Seguridad](SECURITY.md)
- [Contratos y Lineamientos Técnicos](docs/contratos_y_lineamientos.md)
- [Protocolo de Sincronización del Ecosistema](docs/contracts/SYNC_PROTOCOL.md)
- [Registro de Decisiones de Arquitectura (ADRs)](docs/adr/ADRS_ZANATE.md)
- [Google Sign-In en Escritorio](docs/google-sign-in-desktop.md)
- [Requisitos UX](docs/ux/README.md)
- [Pruebas E2E](comunidad_universitaria/integration_test/README.md)
- [Datos de Facultades y Carreras](facultades_usac_db.md)

---

## Cómo Contribuir

Las contribuciones de la comunidad son bienvenidas. Por favor revisa [`CONTRIBUTING.md`](CONTRIBUTING.md) y [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md) antes de abrir un Issue o Pull Request hacia la rama `develop`.

---

## Seguridad y Licencia

- Para reportar vulnerabilidades de forma responsable, consulta [`SECURITY.md`](SECURITY.md).
- Este proyecto se distribuye bajo la **Licencia MIT**. Consulta [`LICENSE`](LICENSE) para más detalles.
