-- ETL-15B: ejecutar despues de las pruebas ETL-14, en la misma transaccion.
DO $documental$
DECLARE d text:='Sacatepéquez'; e text:='20261219_220743_885477'; r text;
BEGIN
 IF (SELECT count(*) FROM etl.candidatos_documentales WHERE (departamento,id_ejecucion)=(d,e))<>675
    OR (SELECT count(DISTINCT sitio_id) FROM etl.candidatos_documentales WHERE (departamento,id_ejecucion)=(d,e))<>75
    OR (SELECT count(*) FROM etl.candidatos_documentales WHERE (departamento,id_ejecucion)=(d,e) AND tipo_original='string')<>626
    OR (SELECT count(*) FROM etl.candidatos_caracteristicas_documentales WHERE (departamento,id_ejecucion)=(d,e))<>375 THEN
    RAISE EXCEPTION 'Inventario documental incompatible';
 END IF;
 IF EXISTS (SELECT 1 FROM etl.candidatos_documentales WHERE publicacion_autorizada)
    OR EXISTS (SELECT 1 FROM etl.candidatos_caracteristicas_documentales WHERE publicacion_autorizada)
    OR EXISTS (SELECT 1 FROM etl.candidatos_caracteristicas_documentales
       WHERE estado_provisional='revision_requerida' AND estado_preparacion='pendiente_revision')
    OR EXISTS (SELECT 1 FROM etl.candidatos_documentales
       WHERE estado_preparacion='pendiente_revision'
         AND (total_candidatos IS DISTINCT FROM 1 OR texto_normalizado IS NULL OR texto_normalizado=''))
    OR EXISTS (SELECT 1 FROM etl.candidatos_documentales
       WHERE campo NOT IN ('region','temporalidad','primer_reporte','hallazgos',
          'antecedentes','historia','arquitectura','distribucion_espacial','bibliografia')) THEN
    RAISE EXCEPTION 'Control de candidatos incorrecto';
 END IF;
 FOREACH r IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
    IF has_table_privilege(r,'etl.candidatos_documentales','SELECT')
       OR has_table_privilege(r,'etl.candidatos_caracteristicas_documentales','SELECT')
       OR has_schema_privilege(r,'etl','USAGE') THEN
       RAISE EXCEPTION 'Acceso privado indebido: %',r;
    END IF;
 END LOOP;
 IF (SELECT count(*) FROM public.sitios)<>185
    OR (SELECT count(*) FROM public.fuentes)<>185
    OR (SELECT count(*) FROM public.sitios_caracteristicas)<>0
    OR (SELECT count(*) FROM public.publicaciones_sitios)<>75
    OR EXISTS (SELECT 1 FROM public.sitios WHERE departamento=d
       AND (region IS NOT NULL OR temporalidad IS NOT NULL OR primer_reporte IS NOT NULL OR hallazgos IS NOT NULL)) THEN
    RAISE EXCEPTION 'Los candidatos no deben modificar el catalogo ni la publicacion';
 END IF;
 RAISE NOTICE 'PASS: 675 textos (626 cadenas), 375 caracteristicas, 75 sitios vinculados y permisos privados';
END;
$documental$;
SELECT campo,estado_preparacion,count(*) AS total
FROM etl.candidatos_documentales
WHERE departamento='Sacatepéquez'
GROUP BY campo,estado_preparacion ORDER BY campo,estado_preparacion;
SELECT estado_provisional,estado_preparacion,count(*) AS total
FROM etl.candidatos_caracteristicas_documentales
WHERE departamento='Sacatepéquez'
GROUP BY estado_provisional,estado_preparacion ORDER BY estado_provisional,estado_preparacion;
