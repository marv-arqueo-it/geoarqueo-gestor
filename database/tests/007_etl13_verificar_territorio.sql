-- ETL-13. Solo dentro de la transacción de simulación del laboratorio.
DO $territorio$
DECLARE
    d text; e text; r jsonb; ids text[]; aportes uuid[]; no_concordante text;
    autor constant uuid:='00000000-0000-4000-8000-000000000011';
    revisor constant uuid:='00000000-0000-4000-8000-000000000012';
BEGIN
    IF current_database()<>'geoarqueo_integracion_pruebas'
       OR current_user<>'etl_lab_admin'
       OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet
       OR inet_server_port() IS DISTINCT FROM 55432 THEN
        RAISE EXCEPTION 'Destino distinto del laboratorio';
    END IF;
    SELECT p->>'departamento',p->>'id_ejecucion' INTO STRICT d,e FROM pg_temp._geo_etl_paquete;
    IF (SELECT count(*) FROM public.sitios WHERE departamento=d AND municipio IS NULL)<>75
       OR (SELECT count(*) FROM etl.propuestas_territoriales)<>0 THEN
        RAISE EXCEPTION 'Estado inicial incorrecto';
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_roles x WHERE x.rolname IN ('anon','authenticated','service_role')
        AND (has_schema_privilege(x.rolname,'etl','USAGE,CREATE')
             OR has_table_privilege(x.rolname,'etl.propuestas_territoriales','SELECT,INSERT,UPDATE,DELETE')
             OR has_table_privilege(x.rolname,'etl.candidatos_territoriales','SELECT'))
    ) OR NOT (SELECT relrowsecurity FROM pg_class WHERE oid='etl.propuestas_territoriales'::regclass)
      OR has_function_privilege('anon','public.listar_etl_territorio(text,text,text,integer)','EXECUTE')
      OR has_function_privilege('anon','public.proponer_lote_territorial(text,text,text[])','EXECUTE')
      OR has_function_privilege('anon','public.revisar_lote_territorial(text,text,uuid[],text,text)','EXECUTE') THEN
        RAISE EXCEPTION 'Permisos territoriales incorrectos';
    END IF;
    SELECT array_agg(c.id_ficha ORDER BY c.id_ficha) INTO ids
    FROM etl.candidatos_territoriales c WHERE (c.departamento,c.id_ejecucion)=(d,e);
    IF cardinality(ids) IS DISTINCT FROM 64 THEN
        RAISE EXCEPTION 'Se esperaban 64 concordancias de catálogo; obtenido %',cardinality(ids);
    END IF;
    SELECT f.id_ficha INTO STRICT no_concordante FROM etl.fichas f
    WHERE (f.departamento,f.id_ejecucion)=(d,e) AND NOT f.id_ficha=ANY(ids) ORDER BY f.id_ficha LIMIT 1;
    PERFORM set_config('request.jwt.claim.sub','',true);
    BEGIN
        PERFORM public.listar_etl_territorio('revisar',d,e,0);
        RAISE EXCEPTION 'FAIL: anónimo admitido' USING ERRCODE='XX000';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM set_config('request.jwt.claim.sub',revisor::text,true);
    BEGIN
        PERFORM public.proponer_lote_territorial(d,e,ARRAY[ids[1]]);
        RAISE EXCEPTION 'FAIL: revisor propone como administrador' USING ERRCODE='XX000';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM set_config('request.jwt.claim.sub',autor::text,true);
    r:=public.listar_etl_territorio('proponer',d,e,0);
    IF r->'total' IS DISTINCT FROM '64'::jsonb OR jsonb_array_length(r->'fichas')<>64 THEN
        RAISE EXCEPTION 'Listado territorial incorrecto: %',r->'total';
    END IF;
    BEGIN
        PERFORM public.proponer_lote_territorial(d,e,ARRAY[ids[1],no_concordante]);
        RAISE EXCEPTION 'FAIL: ficha no concordante admitida' USING ERRCODE='XX000';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM NOT LIKE 'Ficha sin concordancia elegible%' THEN RAISE; END IF;
    END;
    IF (SELECT count(*) FROM etl.propuestas_territoriales)<>0
       OR (SELECT count(*) FROM public.aportes)<>75 THEN
        RAISE EXCEPTION 'Rollback de propuesta territorial incompleto';
    END IF;
    r:=public.proponer_lote_territorial(d,e,ids);
    IF r->'procesadas' IS DISTINCT FROM '64'::jsonb
       OR (SELECT count(*) FROM public.sitios WHERE departamento=d AND municipio IS NOT NULL)<>0
       OR (SELECT count(*) FROM public.aportes WHERE estado='pendiente' AND campo='departamento')<>64 THEN
        RAISE EXCEPTION 'Se alteró el territorio antes de revisión';
    END IF;
    BEGIN
        PERFORM public.proponer_lote_territorial(d,e,ARRAY[ids[1]]);
        RAISE EXCEPTION 'FAIL: propuesta duplicada admitida' USING ERRCODE='XX000';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM NOT LIKE 'Ficha sin concordancia elegible%' THEN RAISE; END IF;
    END;
    SELECT array_agg(t.aporte_id ORDER BY t.aporte_id) INTO aportes
    FROM etl.propuestas_territoriales t WHERE (t.departamento,t.id_ejecucion)=(d,e);
    r:=public.listar_etl_territorio('revisar',d,e,0);
    IF r->'total' IS DISTINCT FROM '0'::jsonb THEN RAISE EXCEPTION 'Listado propio indebido'; END IF;
    BEGIN
        PERFORM public.revisar_lote_territorial(d,e,ARRAY[aportes[1]],'aprobado','Prueba autoaprobacion');
        RAISE EXCEPTION 'FAIL: autoaprobacion admitida' USING ERRCODE='XX000';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM set_config('request.jwt.claim.sub',revisor::text,true);
    r:=public.listar_etl_territorio('revisar',d,e,0);
    IF r->'total' IS DISTINCT FROM '64'::jsonb THEN RAISE EXCEPTION 'Revisión independiente incompleta'; END IF;
    r:=public.revisar_lote_territorial(d,e,aportes,'aprobado','Ensayo de contraste documental independiente');
    IF r->'procesadas' IS DISTINCT FROM '64'::jsonb
       OR (SELECT count(*) FROM public.sitios WHERE departamento=d AND municipio IS NOT NULL)<>64
       OR (SELECT count(*) FROM public.sitios WHERE departamento=d AND municipio IS NULL)<>11
       OR (SELECT count(*) FROM public.sitios)<>185
       OR (SELECT count(*) FROM public.fuentes)<>185
       OR (SELECT count(*) FROM public.publicaciones_sitios)<>1
       OR (SELECT count(*) FROM public.auditoria a WHERE a.aporte_id=ANY(aportes) AND a.accion='aprobado' AND a.actor=revisor)<>64
       OR (SELECT count(*) FROM etl.propuestas_territoriales t
           JOIN etl.candidatos_territoriales c USING(departamento,id_ejecucion,id_ficha)
           WHERE c.municipio_actual=c.municipio)<>64 THEN
        RAISE EXCEPTION 'Resultado territorial incorrecto';
    END IF;
    RAISE NOTICE 'PASS: 64 municipios validados, 11 pendientes, 185 sitios y ninguna publicación nueva';
END;
$territorio$;
