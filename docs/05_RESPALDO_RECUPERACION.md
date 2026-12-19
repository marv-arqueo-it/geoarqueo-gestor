# Política y procedimiento de respaldo y recuperación

Plan aprobado por el responsable el 11 de diciembre de 2026. Automatización PostgreSQL aceptada por el responsable el 12 de diciembre de 2026.

## Frecuencias
- PostgreSQL: semanal y antes de migraciones.
- Storage privado: semanal y antes de cambios destructivos.
- Código: cada cambio aprobado; conservar copia independiente de GitHub.
- Configuración: cada modificación.
- Inventario: después de cada carga departamental.
- Restauración aislada: trimestral.

## Procedimiento
Responsable: administrador del proyecto. Registrar fecha UTC, versión/commit, alcance, cantidad de objetos, tamaño, hash SHA-256, resultado y ubicación de copia. Usar herramientas PostgreSQL compatibles y conexión autorizada; verificar alcance del dump (esquemas, datos, roles y permisos). No incluir contraseñas en comandos registrados. Exportar objetos Storage privados por separado y conservar correspondencia ruta/metadatos. Documentar Auth, perfiles, políticas, configuración de correo y URLs; un dump de public no recupera usuarios ni sesiones. Verificar mecanismo de migración Auth soportado por el proveedor antes de declarar recuperación completa.

Cifrar copias antes de almacenarlas fuera del proveedor; limitar acceso, custodiar claves por separado. No subir copias a GitHub. Retención inicial propuesta: cuatro semanales y tres mensuales, sujeta a capacidad y aprobación. Objetivo provisional de pérdida máxima: siete días; RTO por medir.

## Restauración
Crear entorno aislado, sin usuarios externos ni publicación automática. Restaurar esquema y datos compatibles, configurar Auth y Storage, reconciliar UUID y perfiles, verificar RLS y objetos, comparar conteos y hashes, probar login, roles, aportes, revisión y exportación. Registrar duración, diferencias y decisión. No sobrescribir producción durante pruebas. En incidente real, suspender escrituras, conservar evidencia, seleccionar copia verificada y aprobar cambio de servicio tras validación. Si falla, conservar producción original y escalar.

## Registro
Fecha | Tipo | Alcance | Hash | Ubicación privada | Resultado | Responsable | Restauración

## Cierre H10.4 — 12 de diciembre de 2026

El responsable confirmó respaldo manual, inventario, SHA-256, protección y copia externa, respaldo Auth y Storage y restauración de prueba. Los detalles de Auth, Storage, conteos restaurados y duración no se han revisado; conservar evidencias privadas antes de declarar recuperación integral.

### Automatización PostgreSQL
- Servidor 17.12; cliente 18.6; Windows PowerShell.
- Script: scripts/backup_database.ps1. Alcance: esquema public, formato custom, sin restauración sobre producción.
- Configuración fuera del repositorio: D:\Arqueolab\Respaldos\Configuraciones\postgres.json (host del Session pooler), postgres.credential.xml (DPAPI, usuario completo postgres.referencia y contraseña), supabase-ca.crt (CA de confianza).
- Ejecutar con la misma cuenta Windows que creó la credencial. TLS verify-full, puerto 5432. No versionar credenciales ni respaldos.
- Genera dump, inventario, SHA-256 y bitácora; comprueba lectura mediante pg_restore --file=NUL. Esta lectura no equivale a restauración.
- Programador de tareas: GeoArqueo - Respaldo PostgreSQL, frecuencia semanal; domingo 02:00 propuesto, verificar horario real. Acción powershell.exe -NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "D:\Arqueolab\geoarqueo-gestor\scripts\backup_database.ps1". No ejecutar instancias simultáneas.
- Prueba bajo demanda: responsable confirmó 10/10, LastTaskResult 0, nuevo dump, inventario, hash, bitácora sin errores y próxima ejecución. No se ha observado aún una ejecución disparada por el calendario.
- Verificar cada semana resultado, fecha del nuevo archivo y hash; conservar copia externa cifrada. Si falla, revisar log, disponibilidad del equipo, certificado y credencial. No reducir controles TLS.
- Retención automática, alertas, copia externa automática y automatización Auth/Storage pendientes. RTO no medido en evidencia revisada.
- El script usa rutas locales fijas y conserva archivos parciales ante fallos; revisar manualmente sin confundirlos con copias válidas. La contraseña existe temporalmente en el entorno del proceso; restringir acceso al equipo y a la cuenta.

Aceptación operativa de automatización PostgreSQL: superada según reporte del responsable. Recuperación integral: evidencia documental pendiente.

## ETL-09D — Ampliación del respaldo PostgreSQL

El responsable confirmó la instalación de la migración 009 en Supabase, RLS en seis tablas, permisos restringidos e integridad operativa. El script de respaldo incluye ahora `--schema=public --schema=etl` en el mismo archivo custom. Se mantienen la conexión TLS, las credenciales DPAPI, el inventario, SHA-256 y la tarea semanal sin cambios. Antes de recibir datos ETL permanentes, ejecutar la tarea bajo demanda, comprobar su resultado, revisar el inventario de ambos esquemas y realizar una restauración aislada. Esta última prueba sigue pendiente; los respaldos de Auth y Storage permanecen separados.
