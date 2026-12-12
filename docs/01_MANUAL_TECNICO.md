# Manual técnico — candidato v1.0

## Arquitectura
Vite/JavaScript estático, GitHub Pages, Supabase Auth, PostgreSQL y Storage privado. Repositorio público: https://github.com/marv-arqueo-it/geoarqueo-gestor. Producción: https://marv-arqueo-it.github.io/geoarqueo-gestor/.

## Instalación local
Clonar repositorio, usar Node 22 compatible con workflow, copiar .env.example a .env.local y configurar VITE_SUPABASE_URL y VITE_SUPABASE_PUBLISHABLE_KEY. Nunca usar service_role en cliente. Ejecutar npm ci, npm run dev y npm run build. No publicar .env.local ni datos privados.

## Base de datos nueva
Crear proyecto aislado, aplicar migraciones 001 a 008 en orden una sola vez, revisar errores antes de continuar. Crear usuario administrador en Auth y perfil correspondiente en public.perfiles. Desactivar registro público y acceso anónimo. Configurar URLs de redirección. Ejecutar pruebas SQL compatibles con esquema actual; revisar scripts antiguos antes de usarlos. Importar fichas mediante scripts/importar_fichas.py tras revisar informe. No reaplicar migraciones a producción sin verificar estado.

## Despliegue
Settings > Pages > GitHub Actions. Configurar variables VITE_SUPABASE_URL y VITE_SUPABASE_PUBLISHABLE_KEY en Actions. Workflow .github/workflows/main.yml manual, Node 22, npm ci, npm run build, artefacto dist y deploy. Verificar build/deploy y pruebas funcionales. Para revertir, seleccionar código previamente validado y desplegar mediante cambio revisado; no revertir esquema automáticamente.

## Mantenimiento
src/dashboard.js: módulos del gestor; src/services/client.js: conexión; src/styles/main.css: estilos; database/migrations: esquema y RPC; database/tests: pruebas; scripts: importación y validación. Mantener lockfile versionado. Revisar npm audit sin aplicar cambios forzados. Consultar 05_RESPALDO_RECUPERACION.md antes de cambios de datos.

## Estado
Despliegue y 14 pruebas funcionales confirmados. Seguridad complementaria y recuperación pendientes. Este manual sustituye como referencia operativa las instrucciones iniciales de ARQUITECTURA_INSTALACION.md, conservado como antecedente histórico.
