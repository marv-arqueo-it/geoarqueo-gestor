# ETL-11C: homonimos documentados

La migracion 011 se instala **despues de 010 y antes de crear cualquier propuesta ETL**. Si el laboratorio ya tiene 010, aplicar solo 011. El script de preparacion de una base nueva instala ambas. No reinstalar 010 ni restaurar datos de produccion.

Los nombres se conservan sin sufijos. Una decision de homonimia registra un par de fichas del mismo lote, del mismo departamento y con el mismo nombre normalizado, un administrador real, una justificacion y la fecha. No valida el municipio, no aprueba aportes y no autoriza publicaciones. Los originales y decisiones historicas permanecen en el esquema privado. En caso de tres o mas homonimos, deben resolverse todos los pares.

El paso de aprobacion conserva la comprobacion de duplicados bajo el bloqueo existente. Solo se admite una colision si la propuesta y el sitio existente estan enlazados a dos fichas del mismo lote con una decision de homonimia entre ambas. Una propuesta manual u otro lote no pueden usar esa excepcion. Se conserva la prohibicion de autoaprobacion. La aprobacion registra el ID operativo en etl.propuestas.sitio_operativo y mantiene la auditoria habitual.

## Laboratorio ya existente

1. Actualizar la rama del PR.
2. Verificar el destino local 127.0.0.1:55432, base geoarqueo_integracion_pruebas. Verificar etl.propuestas vacia; aplicar 011 con ON_ERROR_STOP.
3. Ejecutar scripts/probar_etl11b.py con el simulacion_etl.sql original del lote privado validado. No modificar el archivo original ni copiarlo al repositorio.
4. La prueba debe bloquear el par sin decision; registrar una decision de ensayo con el administrador ficticio; generar 75 propuestas pendientes; bloquear reejecucion y autoaprobacion; aprobar las dos fichas del par con el revisor ficticio; bloquear una propuesta manual homonima; revertir todo. Resultado final: 110 sitios sinteticos, una publicacion sintetica, cero propuestas y decisiones nuevas. Se prueban dos aprobaciones, no la revision de las 75 fichas.
5. RLS y ACL se verifican en el laboratorio; la identidad de Auth es una simulacion local y no sustituye pruebas de API reales.

## Produccion, solo despues de pruebas y autorizacion

Con respaldo preventivo, instalar 010 y 011 revisadas. La funcion privada etl.confirmar_homonimia acepta departamento, id de ejecucion, los dos id_ficha, UUID de la cuenta propia de administrador y justificacion documental. El operador de confianza registra su propia decision; no suplanta otras cuentas. No existe una autorizacion territorial automatica. Solo registrar una decision cuando el responsable haya contrastado el documento. Simular etl.preparar_propuestas antes de aplicar el lote. Las dos decisiones de aprobacion de sitios se mantienen a cargo de una cuenta independiente. No se publican datos automaticamente.

La regla por pares es deliberadamente conservadora: las coincidencias con sitios manuales u otros lotes se bloquean para una conciliacion posterior. Los casos de sitios intermunicipales, alias y duplicados reales quedan pendientes de un mecanismo de conciliacion especifico.
