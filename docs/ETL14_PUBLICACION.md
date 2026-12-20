# ETL-14 — Autorización por lotes y exportación mínima

## Orden de instalación

1. Verificar que ETL-13 ya fue completado en producción. Para Sacatepéquez,
   confirmar efectivamente los 64 municipios o revisar las excepciones.
2. Instalar 014_etl_publicacion_lotes.sql **solo en el laboratorio** con 001–013.
3. Ejecutar scripts/probar_etl11b.py con la simulación original. El ensayo
   autoriza 64 municipales y 11 departamentales de forma expresa, verifica
   exportación, auditoría y revocación y revierte todo.
4. Tras superar las pruebas, respaldar producción, instalar 014, fusionar PR y
   ejecutar un nuevo workflow de despliegue desde main.
5. Administrador: Publicaciones → Autorización de publicaciones ETL por lotes.
   Elegir lote y revisar la vista previa de las fichas; confirmar selección y
   justificar. Los candidatos con municipio deben contar con revisión
   independiente registrada. Las concordancias todavía sin municipio quedan
   bloqueadas. Las fichas sin concordancia solo son elegibles a precisión
   departamental y requieren consentimiento adicional; es válido mantenerlas privadas.
6. Descargar JSON autorizado completo. La web no se modifica automáticamente.
   No usar paquete ETL ni exportaciones privadas. Verificar conteos en Supabase.

La selección se limita a 100 fichas por petición. La escritura valida la copia
exacta que vio el administrador y registra la auditoría por sitio. Al aprobar
nuevos datos de un sitio previamente publicado, su copia pública no cambia:
requiere nueva autorización individual. La revocación se refleja en el portal
solo después de reemplazar el JSON completo y desplegarlo. El catálogo histórico
del geoportal es independiente de este flujo y no se elimina al revocar una
autorización superpuesta a una ficha histórica.
