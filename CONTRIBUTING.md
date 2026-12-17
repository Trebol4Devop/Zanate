# Guía de Contribución — Zanate

¡Gracias por tu interés en contribuir a **Zanate**! Este documento resume las convenciones técnicas y de flujo de trabajo del repositorio.

Antes de comenzar, revisa también [`AGENTS.md`](AGENTS.md) y [`docs/contratos_y_lineamientos.md`](docs/contratos_y_lineamientos.md).

## Código de Conducta

Al participar en este proyecto aceptas respetar nuestro [Código de Conducta](CODE_OF_CONDUCT.md).

## Flujo de Ramas y Commits

1. Parte siempre desde la rama **`develop`** actualizada:
   ```bash
   git checkout develop
   git pull origin develop
   git checkout -b tipo/descripcion-corta
   ```
   Ejemplos de prefijos: `feat/`, `fix/`, `docs/`, `refactor/`, `chore/`, `test/`.
2. Haz commits atómicos siguiendo [Conventional Commits](https://www.conventionalcommits.org/):
   - `feat(forum): ...`
   - `fix(marketplace): ...`
   - `docs(readme): ...`
   - `test(groups): ...`
3. Si agregas scripts `.sh` o `.py`, dales permiso de ejecución (`git add --chmod=+x`).
4. Abre tu Pull Request hacia **`develop`** utilizando la [plantilla de PR](.github/pull_request_template.md). Los merges a `develop` se realizan con `--no-ff`. No envíes PRs directos a `main` ni a `beta/release`.

## Reglas Clave de Desarrollo

- **Zero-PII:** nunca almacenes, expongas ni referencies datos personales sensibles (`full_name`, `cui`, `cui_hash`, texto OCR, etc.). Consulta [`docs/contratos_y_lineamientos.md`](docs/contratos_y_lineamientos.md).
- **Base de datos y migraciones:**
  - Los cambios de esquema van como nuevas migraciones versionadas en `supabase/migrations/` (`supabase migration new nombre`).
  - Nunca edites migraciones ya aplicadas ni ejecutes `supabase db reset --linked`.
  - Si modificas migraciones o contratos compartidos, mantén compatibilidad con el ecosistema (*Expand-and-Contract*) y sincroniza con el repositorio hermano cuando corresponda.
- **Claves y secretos:** nunca subas claves `service_role`, tokens ni credenciales de OAuth o Cloudflare al repositorio.

## Verificaciones Obligatorias

Antes de abrir un Pull Request, ejecuta desde la raíz del repositorio:

```bash
python3 scripts/ci/check_sql_contracts.py
python3 scripts/ci/check_ecosystem_sync.py
./scripts/sync-supabase-migrations.sh --check
```

Si modificas código Flutter (en `comunidad_universitaria/`):

```bash
cd comunidad_universitaria
flutter analyze
flutter test
```

Si modificas SQL o pruebas pgTAP (con Supabase local iniciado):

```bash
supabase test db --local
```
