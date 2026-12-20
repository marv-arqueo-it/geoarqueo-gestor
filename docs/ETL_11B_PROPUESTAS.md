# ETL-11B — Puente de recepción a revisión

**Actualización ETL-11C:** para el lote de Sacatepéquez se detectó un par homónimo real. Instalar también la migración 011 y seguir [ETL_11C_HOMONIMOS.md](ETL_11C_HOMONIMOS.md). Los controles iniciales de 010 deben bloquear dicho par hasta registrar su decisión. Las pruebas automatizadas vigentes ya incluyen esta comprobación.

Requiere las migraciones 001–009 y una recepción privada verificada. Instalar 010 primero en laboratorio. La migración agrega `etl.propuestas` y `etl.preparar_propuestas`; no cambia funciones, políticas ni restricciones operativas existentes. La función es SECURITY INVOKER, sin permisos a los roles de API, y no se debe exponer el esquema etl.

## Alcance

Cada ficha provisional genera un aporte pendiente `nuevo_sitio`, con nombre, departamento, municipio NULL, documento fuente y rango de páginas PDF. El ID de la ficha ETL queda enlazado al ID del aporte en etl.propuestas. No se copian características, campos narrativos privados, coordenadas ni imágenes. Los candidatos territoriales y las interpretaciones documentales se mantienen en etl. La referencia documental es provisional; debe completarse bibliográficamente al revisar.

El operador de BD elige explícitamente **su propia cuenta de administrador** como autor; debe existir otro revisor/administrador. La función no autentica por sí sola la identidad humana del operador, por lo que es exclusiva del operador privado de confianza. La revisión posterior se realiza con otra cuenta mediante el flujo habitual de Gestor. La función de publicación existente sigue siendo independiente. Las banderas de recepción de migración 009 se conservan falsas; no representan una decisión de revisión.

La simulación bloquea entradas inválidas, nombres repetidos exactos normalizados por minúsculas/espacios exteriores y coincidencias con el catálogo o aportes pendientes. No es deduplicación semántica ni validación arqueológica. Si hay colisiones, se bloquea el lote completo. La clave de trazabilidad impide repetir el mismo lote. La revisión existente vuelve a controlar duplicados; las altas manuales concurrentes no usan el mismo bloqueo que esta función, por lo que se recomienda no ejecutar la preparación durante otras cargas masivas.

## Laboratorio

Usar una base aislada que disponga del esquema operativo, perfiles de laboratorio independientes y del lote privado (no una base vacía con solo migración 009). Comprobar destino y crear respaldo antes de instalar. Ejecutar 010 como propietario del esquema.

```sql
SELECT current_database(), current_user, inet_server_addr(), inet_server_port();
SELECT id, rol FROM public.perfiles WHERE rol IN ('administrador','revisor');
SELECT departamento, id_ejecucion FROM etl.ejecuciones;
SELECT r.rolname, has_schema_privilege(r.rolname,'etl','USAGE'),
       has_table_privilege(r.rolname,'etl.propuestas','SELECT,INSERT,UPDATE,DELETE'),
       has_function_privilege(r.rolname,
          'etl.preparar_propuestas(text,text,uuid,integer,boolean)','EXECUTE')
FROM pg_roles r WHERE r.rolname IN ('anon','authenticated','service_role');
```

Los tres permisos de cada rol de API deben ser falsos. Sustituir el UUID por la cuenta propia de laboratorio y usar los datos del lote. En Sacatepéquez el lote validado contiene 75 fichas.

```sql
SELECT jsonb_pretty(etl.preparar_propuestas(
  'Sacatepéquez','20261219_220743_885477','UUID-DEL-AUTOR'::uuid,75,false));
```

Esperar modo simulación, fichas=75, propuestas_creadas=0, apto=true, invalidas=0, nombres_repetidos=0, colisiones_catalogo_o_pendientes=0 y propuestas_previas=0. Si apto=false, no aplicar.

```sql
BEGIN;
SELECT jsonb_pretty(etl.preparar_propuestas(
  'Sacatepéquez','20261219_220743_885477','UUID-DEL-AUTOR'::uuid,75,true));
SELECT a.estado, count(*)
FROM etl.propuestas e JOIN public.aportes a ON a.id=e.aporte_id
GROUP BY a.estado;
SELECT count(*) FROM public.sitios;
SELECT count(*) FROM public.publicaciones_sitios;
ROLLBACK;
SELECT count(*) FROM etl.propuestas;
```

Esperar 75 pendientes dentro de la transacción, sitios/publicaciones sin cambios, posterior rollback y cero enlaces para el lote (si era nuevo). Verificar también que una repetición del lote aplicado sea bloqueada en pruebas y que los roles API no puedan leer/ejecutar el puente. No instalar en producción antes de superar las pruebas.

## Producción (fase posterior)

Respaldo preventivo, instalación de migración revisada, simulación con el UUID de la cuenta propia y confirmación explícita antes de ejecutar con true. No usar cuentas de terceros. Después de aprobar fichas mediante una cuenta independiente, la auditoría habitual permite resolver el ID operativo generado a partir del aporte:

```sql
SELECT p.id_ficha, a.estado, au.detalle->>'sitio_id' AS sitio_operativo
FROM etl.propuestas p
JOIN public.aportes a ON a.id=p.aporte_id
LEFT JOIN public.auditoria au ON au.aporte_id=a.id AND au.accion='aprobado'
WHERE p.departamento='Sacatepéquez'
ORDER BY p.id_ficha;
```

La aprobación de 75 propuestas crearía hasta 75 sitios operativos nuevos. Ninguna publicación se realiza de forma automática. La validación de municipios, características y derechos de imágenes, así como una revisión por lotes con selección explícita, son actividades posteriores.
