# Seguridad — cierre H07.2 pendiente

Controles implementados en migraciones: Auth, perfiles, RLS, RPC con validación, auditoría, bucket privado y exportación restringida. La interfaz no es frontera de seguridad. H09.3: 14 pruebas funcionales reportadas, no auditoría independiente.

Pruebas pendientes con cuentas y objetos desechables: carga anónima, carpeta ajena, escritura directa de metadatos, eliminación de original registrado, autoaprobación, URL pública de original, exportación por colaborador y ausencia de publicación automática. Registrar controles positivos y negativos; errores de red no equivalen a denegación. Ejecutar scripts/probar_rls.mjs y scripts/probar_archivos.mjs según roles; estos no cubren todas las escrituras. No probar destrucción sobre originales reales.

Auditar historial Git y npm audit; nunca publicar service_role, contraseñas, copias o datos privados. Revisar validación real de imágenes, EXIF, limpieza de huérfanos y derechos antes de publicar derivados. Ante exposición, restringir acceso, rotar secretos afectados y evaluar historial y copias. No incorporar externos hasta cierre.
