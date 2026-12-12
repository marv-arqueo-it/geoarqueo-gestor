# Mantenimiento

Antes de cambios: git status, git pull, respaldo verificado y revisión de migraciones. Usar rama de trabajo para cambios funcionales, npm ci, npm run build y pruebas por rol. Revisar npm audit; no aplicar --force sin evaluar impacto. Mantener package-lock.json. Desplegar manualmente desde Actions y verificar ejecución y login.

Diagnóstico: 403 Git implica revisar identidad y permisos; npm ci requiere lockfile compatible; configure-pages requiere Pages habilitado con Actions. Fallos Auth: revisar URL API, clave publicable y configuración de redirección sin divulgar secretos. Fallos de acceso: revisar perfil y RLS, no deshabilitarlos como solución. Documentar incidente, commit, evidencia, resolución y prueba. Restaurar código validado sin revertir automáticamente base de datos.
