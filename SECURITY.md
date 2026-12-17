# Política de Seguridad

## Versiones Soportadas

Las correcciones de seguridad se aplican activamente sobre la rama de integración **`develop`** y se promueven a las ramas de lanzamiento (`beta/release`, `main`).

## Principios de Seguridad del Proyecto

- **Arquitectura Zero-PII:** Zanate evita almacenar datos personales identificables (DPI/CUI, nombres legales o texto OCR) en tablas públicas y en almacenamiento local.
- **Separación de claves:** la aplicación cliente Flutter utiliza únicamente la clave pública `anon` de Supabase. Las claves `service_role`, secretos OAuth y tokens de Cloudflare nunca deben incluirse en el código fuente ni en el historial de Git.
- **RLS estricto:** las tablas en Supabase protegen sus lecturas y escrituras mediante políticas Row Level Security (RLS) y funciones RPC verificadas.

## Cómo Reportar una Vulnerabilidad

Si descubres una vulnerabilidad de seguridad (por ejemplo, exposición de PII, bypass de RLS, fuga de credenciales o ejecución no autorizada en Workers/Edge Functions):

1. **No abras un issue público** con los detalles de explotación.
2. Utiliza la pestaña **Security → Advisories → Report a vulnerability** en el repositorio de GitHub (`Trebol4Devop/Zanate`) para enviar un reporte privado.
3. Incluye una descripción clara del impacto, los pasos para reproducir y, si es posible, una sugerencia de mitigación.

Nos comprometemos a revisar el reporte, confirmar su recepción y coordinar la corrección antes de divulgar detalles públicos.
