-- ETL-15C: ejecutar despues de la simulacion 15B, antes de ROLLBACK.
DO $revision_documental$
DECLARE
 d text:='Sacatepéquez'; e text:='20261219_220743_885477';
 adm uuid:='00000000-0000-4000-8000-000000000011';
 rev uuid:='00000000-0000-4000-8000-000000000012';
 x record; y record; z record; w record;
 ids uuid[]; id_rechazo uuid; r jsonb; copia jsonb; total_aportes integer;
BEGIN
 SELECT jsonb_agg(contenido ORDER BY sitio_id) INTO copia FROM public.publicaciones_sitios;
 SELECT count(*) INTO total_aportes FROM public.aportes;
 SELECT * INTO STRICT x FROM etl.enriquecimiento_revisable WHERE (departamento,id_ejecucion)=(d,e)
   AND campo IN ('region','temporalidad','primer_reporte','hallazgos') ORDER BY clave LIMIT 1;
 SELECT * INTO STRICT y FROM etl.enriquecimiento_revisable WHERE (departamento,id_ejecucion)=(d,e)
   AND campo IN ('antecedentes','historia','arquitectura','distribucion_espacial','bibliografia') ORDER BY clave LIMIT 1;
 SELECT * INTO STRICT z FROM etl.enriquecimiento_revisable WHERE (departamento,id_ejecucion)=(d,e)
   AND campo_aporte='caracteristica' AND propuesta->>'estado'='documentado' ORDER BY clave LIMIT 1;
 SELECT * INTO STRICT w FROM etl.enriquecimiento_revisable WHERE (departamento,id_ejecucion)=(d,e)
   AND campo_aporte<>'caracteristica' AND clave NOT IN (x.clave,y.clave) ORDER BY clave LIMIT 1;
 IF has_function_privilege('anon','public.listar_etl_documentacion(text,text,text,integer)','EXECUTE')
    OR has_function_privilege('service_role','public.proponer_lote_documental(text,text,text[])','EXECUTE')
    OR has_table_privilege('authenticated','etl.propuestas_documentales','SELECT')
    OR has_table_privilege('authenticated','etl.enriquecimiento_revisable','SELECT') THEN
   RAISE EXCEPTION 'Permisos indebidos'; END IF;
 PERFORM set_config('request.jwt.claim.sub','',true);
 BEGIN
   PERFORM public.listar_etl_documentacion('revisar',d,e,0);
   RAISE EXCEPTION 'FAIL anonimo admitido' USING ERRCODE='XX000';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',rev::text,true);
 BEGIN
   PERFORM public.proponer_lote_documental(d,e,ARRAY[x.clave]);
   RAISE EXCEPTION 'FAIL revisor preparo lote' USING ERRCODE='XX000';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',adm::text,true);
 r:=public.listar_etl_documentacion('proponer',d,e,0);
 IF (r->>'total')::integer<4 OR jsonb_array_length(r->'fichas')>20 THEN RAISE EXCEPTION 'Listado incorrecto'; END IF;
 BEGIN
   PERFORM public.proponer_lote_documental(d,e,ARRAY[x.clave,'candidato inexistente']);
   RAISE EXCEPTION 'FAIL seleccion invalida admitida' USING ERRCODE='XX000';
 EXCEPTION WHEN raise_exception THEN
   IF SQLERRM NOT LIKE 'Candidato no elegible%' THEN RAISE; END IF;
 END;
 IF (SELECT count(*) FROM etl.propuestas_documentales)<>0 THEN RAISE EXCEPTION 'Atomicidad incumplida'; END IF;
 r:=public.proponer_lote_documental(d,e,ARRAY[x.clave,y.clave,z.clave,w.clave]);
 IF r->'procesadas' IS DISTINCT FROM '4'::jsonb OR (SELECT count(*) FROM public.aportes)<>total_aportes+4
   OR (SELECT count(*) FROM public.sitios_caracteristicas)<>0
   OR (SELECT to_jsonb(s)->>x.campo FROM public.sitios s WHERE s.id=x.sitio_id) IS NOT NULL
   OR (SELECT to_jsonb(s)->>y.campo FROM public.sitios s WHERE s.id=y.sitio_id) IS NOT NULL
 THEN RAISE EXCEPTION 'Preparacion modifico datos o fue incompleta'; END IF;
 BEGIN
   PERFORM public.proponer_lote_documental(d,e,ARRAY[x.clave]);
   RAISE EXCEPTION 'FAIL repeticion admitida' USING ERRCODE='XX000';
 EXCEPTION WHEN raise_exception THEN
   IF SQLERRM NOT LIKE 'Candidato no elegible%' THEN RAISE; END IF;
 END;
 SELECT array_agg(t.aporte_id ORDER BY t.aporte_id) INTO ids FROM etl.propuestas_documentales t
 WHERE (t.departamento,t.id_ejecucion)=(d,e) AND jsonb_build_array(t.id_ficha,t.campo)::text<>w.clave;
 SELECT t.aporte_id INTO STRICT id_rechazo FROM etl.propuestas_documentales t
 WHERE (t.departamento,t.id_ejecucion,t.id_ficha,t.campo)=(d,e,w.id_ficha,w.campo);
 BEGIN
   PERFORM public.revisar_lote_documental(d,e,ids,'aprobado','Ensayo de autoaprobacion');
   RAISE EXCEPTION 'FAIL autoaprobacion admitida' USING ERRCODE='XX000';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',rev::text,true);
 r:=public.listar_etl_documentacion('revisar',d,e,0);
 IF r->'total' IS DISTINCT FROM '4'::jsonb THEN RAISE EXCEPTION 'Bandeja de revision incorrecta'; END IF;
 r:=public.revisar_lote_documental(d,e,ARRAY[id_rechazo],'rechazado','Ensayo de rechazo');
 IF r->'procesadas' IS DISTINCT FROM '1'::jsonb
   OR (SELECT to_jsonb(s)->>w.campo FROM public.sitios s WHERE s.id=w.sitio_id) IS NOT NULL THEN
   RAISE EXCEPTION 'Rechazo incorrecto'; END IF;
 r:=public.revisar_lote_documental(d,e,ids,'aprobado','Ensayo local de contraste documental');
 IF r->'procesadas' IS DISTINCT FROM '3'::jsonb
    OR (SELECT to_jsonb(s)->>x.campo FROM public.sitios s WHERE s.id=x.sitio_id) IS DISTINCT FROM x.propuesta->>'valor'
    OR (SELECT to_jsonb(s)->>y.campo FROM public.sitios s WHERE s.id=y.sitio_id) IS DISTINCT FROM y.propuesta->>'valor'
    OR NOT EXISTS(SELECT 1 FROM public.sitios_caracteristicas WHERE sitio_id=z.sitio_id AND tipo=z.campo
       AND estado=z.propuesta->>'estado' AND evidencia=z.propuesta->>'evidencia')
    OR (SELECT count(*) FROM public.auditoria WHERE aporte_id=ANY(ids) AND actor=rev AND accion='aprobado')<>3
    OR (SELECT jsonb_agg(contenido ORDER BY sitio_id) FROM public.publicaciones_sitios) IS DISTINCT FROM copia
    OR (SELECT count(*) FROM public.sitios)<>185 OR (SELECT count(*) FROM public.fuentes)<>185 THEN
   RAISE EXCEPTION 'Revision documental o aislamiento publico incorrectos'; END IF;
 RAISE NOTICE 'PASS: propuestas documentales, rechazo, aprobacion independiente, auditoria y copia publica intacta';
END;
$revision_documental$;
