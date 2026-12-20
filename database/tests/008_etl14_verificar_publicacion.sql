-- ETL-14/15: prueba únicamente dentro de la transacción del laboratorio.
DO $publicacion$
DECLARE
 d text; e text; r jsonb; mun jsonb; dep jsonb; todo jsonb; copia jsonb;
 id_revocar text; v_actor constant uuid:='00000000-0000-4000-8000-000000000011';
 revisor constant uuid:='00000000-0000-4000-8000-000000000012';
BEGIN
 IF current_database()<>'geoarqueo_integracion_pruebas' OR current_user<>'etl_lab_admin'
    OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet
    OR inet_server_port() IS DISTINCT FROM 55432 THEN RAISE EXCEPTION 'Destino incorrecto'; END IF;
 SELECT p->>'departamento',p->>'id_ejecucion' INTO STRICT d,e FROM pg_temp._geo_etl_paquete;
 IF (SELECT count(*) FROM public.publicaciones_sitios)<>1 THEN RAISE EXCEPTION 'Base de publicaciones incorrecta'; END IF;
 -- El control sintético previo a ETL-14 solo tenía dos claves. Completarlo
 -- dentro de la simulación para comprobar el formato histórico real.
 UPDATE public.publicaciones_sitios SET contenido=jsonb_build_object('id',sitio_id,
  'nombre','PRUEBA SINTETICA','departamento','Guatemala','municipio',NULL,
  'precision_geografica','municipal','geometry',NULL) WHERE sitio_id='LAB-ETL-1';
 IF has_table_privilege('authenticated','etl.candidatos_publicacion','SELECT')
    OR has_table_privilege('anon','etl.candidatos_publicacion','SELECT')
    OR has_table_privilege('service_role','etl.candidatos_publicacion','SELECT')
    OR has_function_privilege('anon','public.listar_etl_publicacion(text,text,integer)','EXECUTE')
    OR has_function_privilege('anon','public.autorizar_lote_etl(text,text,jsonb,text,boolean)','EXECUTE')
    OR NOT has_function_privilege('authenticated','public.autorizar_lote_etl(text,text,jsonb,text,boolean)','EXECUTE') THEN
    RAISE EXCEPTION 'Permisos de publicación incorrectos'; END IF;
 SELECT jsonb_agg(v.contenido ORDER BY v.sitio_id) FILTER(WHERE v.contenido->>'precision_geografica'='municipal'),
    jsonb_agg(v.contenido ORDER BY v.sitio_id) FILTER(WHERE v.contenido->>'precision_geografica'='departamental')
 INTO mun,dep FROM etl.candidatos_publicacion v WHERE (v.departamento,v.id_ejecucion)=(d,e);
 IF jsonb_array_length(mun) IS DISTINCT FROM 64 OR jsonb_array_length(dep) IS DISTINCT FROM 11 THEN
    RAISE EXCEPTION 'Candidatos incorrectos'; END IF;
 PERFORM set_config('request.jwt.claim.sub','',true);
 BEGIN
   PERFORM public.listar_etl_publicacion(d,e,0);
   RAISE EXCEPTION 'FAIL: anónimo admitido' USING ERRCODE='XX000';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',revisor::text,true);
 BEGIN
   PERFORM public.autorizar_lote_etl(d,e,jsonb_build_array(mun->0),'Ensayo sin permiso',false);
   RAISE EXCEPTION 'FAIL: revisor autorizó' USING ERRCODE='XX000';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN
   PERFORM public.exportar_sitios_autorizados();
   RAISE EXCEPTION 'FAIL: exportación de revisor admitida' USING ERRCODE='XX000';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',v_actor::text,true);
 r:=public.listar_etl_publicacion(d,e,0);
 IF r->'total' IS DISTINCT FROM '75'::jsonb THEN RAISE EXCEPTION 'Listado incorrecto'; END IF;
 BEGIN
   PERFORM public.autorizar_lote_etl(d,e,jsonb_build_array(mun->0,dep->0),'Ensayo de consentimiento',false);
   RAISE EXCEPTION 'FAIL: precisión departamental implícita' USING ERRCODE='XX000';
 EXCEPTION WHEN raise_exception THEN
   IF SQLERRM NOT LIKE 'Se requiere autorización expresa%' THEN RAISE; END IF;
 END;
 BEGIN
   PERFORM public.autorizar_lote_etl(d,e,jsonb_build_array((mun->0)||jsonb_build_object('nombre','VISTA PREVIA ALTERADA')),
     'Ensayo de copia alterada',false);
   RAISE EXCEPTION 'FAIL: copia alterada admitida' USING ERRCODE='XX000';
 EXCEPTION WHEN raise_exception THEN
   IF SQLERRM NOT LIKE 'La ficha no es elegible%' THEN RAISE; END IF;
 END;
 BEGIN
   PERFORM public.autorizar_lote_etl(d,e,jsonb_build_array(mun->0,mun->0),'Ensayo de repetición',false);
   RAISE EXCEPTION 'FAIL: IDs repetidos' USING ERRCODE='XX000';
 EXCEPTION WHEN raise_exception THEN
   IF SQLERRM NOT LIKE 'Selección repetida%' THEN RAISE; END IF;
 END;
 IF (SELECT count(*) FROM public.publicaciones_sitios)<>1 THEN RAISE EXCEPTION 'Falla de atomicidad'; END IF;
 r:=public.autorizar_lote_etl(d,e,mun,'Ensayo de publicación municipal verificada',false);
 IF r->'autorizadas' IS DISTINCT FROM '64'::jsonb
    OR r->'geoportal_actualizado' IS DISTINCT FROM 'false'::jsonb
    OR (SELECT count(*) FROM public.publicaciones_sitios)<>65 THEN
    RAISE EXCEPTION 'Autorización municipal incorrecta'; END IF;
 BEGIN
   PERFORM public.autorizar_lote_etl(d,e,jsonb_build_array(mun->0),'Ensayo ya autorizado',false);
   RAISE EXCEPTION 'FAIL: repetición admitida' USING ERRCODE='XX000';
 EXCEPTION WHEN raise_exception THEN
   IF SQLERRM NOT LIKE 'La ficha no es elegible%' THEN RAISE; END IF;
 END;
 r:=public.autorizar_lote_etl(d,e,dep,'Ensayo explícito solo departamental',true);
 IF r->'departamentales' IS DISTINCT FROM '11'::jsonb
    OR (SELECT count(*) FROM public.publicaciones_sitios)<>76 THEN
    RAISE EXCEPTION 'Autorización departamental incorrecta'; END IF;
 todo:=public.exportar_sitios_autorizados();
 IF jsonb_array_length(todo)<>76
    OR EXISTS (SELECT 1 FROM jsonb_array_elements(todo) u(x)
      WHERE x->'geometry' IS DISTINCT FROM 'null'::jsonb
        OR (SELECT count(*) FROM jsonb_object_keys(x))<>6
        OR NOT (x ?& ARRAY['id','nombre','departamento','municipio','precision_geografica','geometry'])
        OR (x->>'municipio' IS NULL AND x->>'precision_geografica'<>'departamental')
        OR (x->>'municipio' IS NOT NULL AND x->>'precision_geografica'<>'municipal'))
    OR (SELECT count(*) FROM jsonb_array_elements(todo) u(x)
        WHERE x->>'departamento'=d AND x->>'precision_geografica'='municipal')<>64
    OR (SELECT count(*) FROM jsonb_array_elements(todo) u(x)
        WHERE x->>'departamento'=d AND x->>'precision_geografica'='departamental')<>11
    OR (SELECT count(*) FROM public.auditoria au WHERE au.accion='publicacion_autorizada' AND au.actor=v_actor)<>75 THEN
     RAISE EXCEPTION 'Exportación o auditoría incorrecta'; END IF;
 -- Los datos operativos no cambian la copia ya autorizada por sí solos.
 copia:=mun->0;
 UPDATE public.sitios SET nombre='SINTETICO CAMBIO POSTERIOR' WHERE id=copia->>'id';
 IF NOT (public.exportar_sitios_autorizados() @> jsonb_build_array(copia)) THEN
   RAISE EXCEPTION 'La exportación leyó una modificación no autorizada'; END IF;
 id_revocar:=dep->0->>'id';
 PERFORM public.revocar_publicacion_sitio(id_revocar,'Ensayo de revocación');
 IF jsonb_array_length(public.exportar_sitios_autorizados())<>75
    OR EXISTS(SELECT 1 FROM jsonb_array_elements(public.exportar_sitios_autorizados()) u(x) WHERE x->>'id'=id_revocar) THEN
    RAISE EXCEPTION 'Revocación no excluida de la nueva exportación'; END IF;
 IF (SELECT count(*) FROM public.sitios)<>185 OR (SELECT count(*) FROM public.fuentes)<>185
    OR (SELECT count(*) FROM public.sitios WHERE departamento=d AND municipio IS NOT NULL)<>64 THEN
    RAISE EXCEPTION 'Se alteró el inventario operativo'; END IF;
 RAISE NOTICE 'PASS: 64 municipales y 11 departamentales con consentimiento, exportación mínima, auditoría y revocación';
END;
$publicacion$;
