# Política y procedimiento de respaldo y recuperación

Plan aprobado por el responsable el 11 de diciembre de 2026. Implementación y restauración aún pendientes.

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

No se ha ejecutado todavía un respaldo ni una restauración con este procedimiento.
