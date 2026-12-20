-- SOLO LABORATORIO. Ejecutar dentro de la transaccion de simulacion ETL,
-- antes de su ROLLBACK original. No contiene COMMIT ni cambia el paquete.
DO $pruebas$
DECLARE
    d text;
    e text;
    n integer;
    r jsonb;
    v_aporte uuid;
    v_aporte_b uuid;
    v_manual uuid;
    v_nombre text;
    v_ids uuid[];
    v_conflicto text;
    v_autor constant uuid := '00000000-0000-4000-8000-000000000011';
    v_revisor constant uuid := '00000000-0000-4000-8000-000000000012';
BEGIN
    IF current_database() <> 'geoarqueo_integracion_pruebas'
       OR current_user <> 'etl_lab_admin'
       OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet
       OR inet_server_port() IS DISTINCT FROM 55432 THEN
        RAISE EXCEPTION 'Destino distinto del laboratorio de integracion';
    END IF;
    SELECT p->>'departamento',p->>'id_ejecucion',jsonb_array_length(p->'fichas')
      INTO STRICT d,e,n FROM pg_temp._geo_etl_paquete;
    IF (d,e,n) IS DISTINCT FROM ('Sacatepéquez','20261219_220743_885477',75) THEN
        RAISE EXCEPTION 'Lote de este ensayo no coincide';
    END IF;

    r := etl.preparar_propuestas(d,e,v_autor,n,false);
    RAISE NOTICE 'SIMULACION: %', r;
    IF r->'apto' IS DISTINCT FROM 'false'::jsonb
       OR r->'nombres_repetidos' IS DISTINCT FROM '2'::jsonb
       OR r->'homonimos_pendientes' IS DISTINCT FROM '2'::jsonb
       OR r->'invalidas' IS DISTINCT FROM '0'::jsonb
       OR r->'propuestas_creadas' IS DISTINCT FROM '0'::jsonb
       OR (SELECT count(*) FROM etl.propuestas) <> 0 THEN
        RAISE EXCEPTION 'Control de homonimia inicial incompatible: %', r;
    END IF;
    BEGIN
        PERFORM etl.preparar_propuestas(d,e,v_autor,n,true);
        RAISE EXCEPTION 'FAIL: homonimos no resueltos admitidos' USING ERRCODE='XX000';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM NOT LIKE 'Lote bloqueado:%' THEN RAISE; END IF;
    END;
    RAISE NOTICE 'PASS: duplicado nominal sin resolver bloqueado';

    -- Decision expresada por el responsable documental, simulada con la
    -- cuenta ficticia. No se valida ni se asigna municipio alguno.
    PERFORM etl.confirmar_homonimia(d,e,'ETL-03-F0052','ETL-03-F0053',v_autor,
        'Ensayo local de decision documental: dos fichas corresponden a sitios distintos');
    r := etl.preparar_propuestas(d,e,v_autor,n,false);
    IF r->'apto' IS DISTINCT FROM 'true'::jsonb
       OR r->'nombres_repetidos' IS DISTINCT FROM '2'::jsonb
       OR r->'homonimos_pendientes' IS DISTINCT FROM '0'::jsonb
       OR r->'pares_confirmados' IS DISTINCT FROM '1'::jsonb THEN
        RAISE EXCEPTION 'Conciliacion de homonimia incompatible: %', r;
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_roles u WHERE u.rolname IN ('anon','authenticated','service_role')
        AND (
            has_table_privilege(u.rolname,'etl.homonimos_confirmados','SELECT,INSERT,UPDATE,DELETE')
            OR has_function_privilege(u.rolname,'etl.confirmar_homonimia(text,text,text,text,uuid,text)','EXECUTE')
        )
    ) OR NOT EXISTS (
        SELECT 1 FROM pg_class WHERE oid='etl.homonimos_confirmados'::regclass AND relrowsecurity
    ) THEN RAISE EXCEPTION 'Permisos indebidos en conciliacion'; END IF;
    RAISE NOTICE 'PASS: un par homologado y permisos privados';

    r := etl.preparar_propuestas(d,e,v_autor,n,true);
    IF r->'propuestas_creadas' IS DISTINCT FROM to_jsonb(n)
       OR (SELECT count(*) FROM etl.propuestas) <> n
       OR (SELECT count(*) FROM public.aportes WHERE estado='pendiente') <> n
       OR (SELECT count(*) FROM public.sitios) <> 110
       OR (SELECT count(*) FROM public.publicaciones_sitios) <> 1 THEN
        RAISE EXCEPTION 'Preparacion incompatible';
    END IF;
    RAISE NOTICE 'PASS: 75 propuestas pendientes y conteos operativos conservados';

    r := etl.preparar_propuestas(d,e,v_autor,n,false);
    IF r->'apto' IS DISTINCT FROM 'false'::jsonb
       OR r->'propuestas_previas' IS DISTINCT FROM to_jsonb(n) THEN
        RAISE EXCEPTION 'Duplicacion no detectada';
    END IF;
    BEGIN
        PERFORM etl.preparar_propuestas(d,e,v_autor,n,true);
        RAISE EXCEPTION 'FAIL: intento repetido admitido' USING ERRCODE='XX000';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM NOT LIKE 'Lote bloqueado:%' THEN RAISE; END IF;
    END;
    RAISE NOTICE 'PASS: repeticion bloqueada';

    SELECT p.aporte_id INTO STRICT v_aporte
    FROM etl.propuestas p
    WHERE (p.departamento,p.id_ejecucion,p.id_ficha)=(d,e,'ETL-03-F0052');
    SELECT p.aporte_id INTO STRICT v_aporte_b
    FROM etl.propuestas p
    WHERE (p.departamento,p.id_ejecucion,p.id_ficha)=(d,e,'ETL-03-F0053');
    -- Identidad simulada mediante el sustituto local de auth.uid().
    PERFORM set_config('request.jwt.claim.sub',v_autor::text,true);
    BEGIN
        PERFORM public.revisar_aporte(v_aporte,'aprobado','Ensayo local');
        RAISE EXCEPTION 'FAIL: autoaprobacion admitida' USING ERRCODE='XX000';
    EXCEPTION WHEN insufficient_privilege THEN
        IF SQLERRM NOT LIKE 'No se permite revisar aportes propios%' THEN RAISE; END IF;
    END;
    RAISE NOTICE 'PASS: autoaprobacion bloqueada';

    PERFORM set_config('request.jwt.claim.sub',v_revisor::text,true);
    PERFORM public.revisar_aporte(v_aporte,'aprobado','Ensayo local con revisor independiente');
    PERFORM public.revisar_aporte(v_aporte_b,'aprobado','Ensayo local de segundo homonimo');
    IF (SELECT count(*) FROM public.sitios) <> 112
       OR (SELECT count(*) FROM public.fuentes) <> 112
       OR (SELECT count(*) FROM public.publicaciones_sitios) <> 1
       OR (SELECT count(*) FROM public.aportes WHERE estado='pendiente') <> n-2
       OR (SELECT count(*) FROM public.auditoria
           WHERE aporte_id IN (v_aporte,v_aporte_b) AND actor=v_revisor AND accion='aprobado') <> 2
       OR (SELECT count(*) FROM etl.propuestas p JOIN public.sitios s ON s.id=p.sitio_operativo
           JOIN etl.fichas f ON (f.departamento,f.id_ejecucion,f.id_ficha)=
                              (p.departamento,p.id_ejecucion,p.id_ficha)
           WHERE p.aporte_id IN (v_aporte,v_aporte_b)
             AND s.municipio IS NULL AND s.nombre=btrim(f.nombre)
             AND s.departamento=f.departamento) <> 2 THEN
        RAISE EXCEPTION 'Revision de homonimos incompatible';
    END IF;
    RAISE NOTICE 'PASS: dos sitios distintos con nombre original, sin municipio ni publicacion nueva';

    SELECT f.nombre INTO STRICT v_nombre FROM etl.fichas f
    WHERE (f.departamento,f.id_ejecucion,f.id_ficha)=(d,e,'ETL-03-F0052');
    BEGIN
        -- Una propuesta manual no enlazada con la excepcion sigue bloqueada.
        INSERT INTO public.aportes(autor,campo,valor,fuente,pagina)
        VALUES (v_autor,'nuevo_sitio',jsonb_build_object('nombre',v_nombre,'departamento',d,'municipio',NULL),
                'Ensayo local de duplicado sin decision','PDF 1')
        RETURNING id INTO v_manual;
        PERFORM public.revisar_aporte(v_manual,'aprobado','Ensayo de duplicado no autorizado');
        RAISE EXCEPTION 'FAIL: duplicado manual admitido' USING ERRCODE='XX000';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM NOT LIKE 'Posible duplicado:%' THEN RAISE; END IF;
    END;
    RAISE NOTICE 'PASS: duplicado ajeno al par autorizado bloqueado';

    -- ETL-12: los 73 aportes restantes se prueban en una transaccion atomica.
    r := public.listar_etl_revision(d,e,0);
    IF r->'total' IS DISTINCT FROM '73'::jsonb
       OR jsonb_array_length(r->'fichas')<>73
       OR jsonb_array_length(r->'lotes')<>1 THEN
        RAISE EXCEPTION 'Listado de lote incompatible';
    END IF;
    SELECT array_agg(a.id ORDER BY a.id) INTO v_ids
    FROM public.aportes a JOIN etl.propuestas p ON p.aporte_id=a.id
    WHERE a.estado='pendiente' AND (p.departamento,p.id_ejecucion)=(d,e);
    IF cardinality(v_ids)<>73 THEN RAISE EXCEPTION 'Seleccion de ensayo incompatible'; END IF;

    IF has_function_privilege('anon','public.listar_etl_revision(text,text,integer)','EXECUTE')
       OR has_function_privilege('anon','public.revisar_lote_etl(text,text,uuid[],text,text)','EXECUTE')
       OR NOT has_function_privilege('authenticated','public.listar_etl_revision(text,text,integer)','EXECUTE')
       OR NOT has_function_privilege('authenticated','public.revisar_lote_etl(text,text,uuid[],text,text)','EXECUTE') THEN
        RAISE EXCEPTION 'Permisos de las funciones de revision por lote incompatibles';
    END IF;
    PERFORM set_config('request.jwt.claim.sub','',true);
    BEGIN
        PERFORM public.listar_etl_revision(d,e,0);
        RAISE EXCEPTION 'FAIL: listado anonimo admitido' USING ERRCODE='XX000';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM set_config('request.jwt.claim.sub',v_autor::text,true);
    r := public.listar_etl_revision(d,e,0);
    IF r->'total' IS DISTINCT FROM '0'::jsonb THEN
        RAISE EXCEPTION 'Listado incluye aportes propios';
    END IF;
    BEGIN
        PERFORM public.revisar_lote_etl(d,e,ARRAY[v_ids[1]],'aprobado','Ensayo de autoaprobacion en lote');
        RAISE EXCEPTION 'FAIL: autoaprobacion por lote admitida' USING ERRCODE='XX000';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    PERFORM set_config('request.jwt.claim.sub',v_revisor::text,true);
    BEGIN
        PERFORM public.revisar_lote_etl(d,e,ARRAY[v_ids[1],v_ids[1]],'aprobado','Ensayo de IDs repetidos');
        RAISE EXCEPTION 'FAIL: repeticion admitida' USING ERRCODE='XX000';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM NOT LIKE 'Seleccion repetida:%' AND SQLERRM <> 'Seleccion repetida o nula' THEN RAISE; END IF;
    END;
    BEGIN
        PERFORM public.revisar_lote_etl(d,e,ARRAY[v_ids[1],v_aporte],'aprobado','Ensayo de seleccionado ya revisado');
        RAISE EXCEPTION 'FAIL: seleccionado no pendiente admitido' USING ERRCODE='XX000';
    EXCEPTION WHEN insufficient_privilege THEN NULL;
    END;
    IF (SELECT count(*) FROM public.aportes WHERE estado='pendiente')<>73 THEN
        RAISE EXCEPTION 'Seleccion invalida produjo cambios';
    END IF;
    RAISE NOTICE 'PASS: listado minimo y controles de identidad y seleccion';

    -- Forzar una colision real en la segunda ficha (orden UUID) para demostrar
    -- que la primera aprobacion se revierte si falla la siguiente.
    SELECT a.valor->>'nombre' INTO STRICT v_conflicto FROM public.aportes a WHERE a.id=v_ids[2];
    INSERT INTO public.sitios(id,nombre,departamento)
    VALUES ('LAB-ETL-COLISION',v_conflicto,d);
    BEGIN
        PERFORM public.revisar_lote_etl(d,e,ARRAY[v_ids[1],v_ids[2]],'aprobado','Ensayo de atomicidad');
        RAISE EXCEPTION 'FAIL: colision admitida' USING ERRCODE='XX000';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM NOT LIKE 'Posible duplicado:%' THEN RAISE; END IF;
    END;
    IF (SELECT count(*) FROM public.aportes WHERE id IN (v_ids[1],v_ids[2]) AND estado='pendiente')<>2
       OR (SELECT count(*) FROM public.auditoria)<>2
       OR (SELECT count(*) FROM public.sitios)<>113
       OR (SELECT count(*) FROM public.fuentes)<>112 THEN
        RAISE EXCEPTION 'Rollback atomico de lote incompleto';
    END IF;
    DELETE FROM public.sitios WHERE id='LAB-ETL-COLISION';
    RAISE NOTICE 'PASS: fallo de una ficha revierte la aprobacion previa del mismo lote';

    r := public.revisar_lote_etl(d,e,v_ids,'aprobado','Ensayo de seleccion revisada por cuenta independiente');
    IF r->'procesadas' IS DISTINCT FROM '73'::jsonb
       OR r->'publicacion_autorizada' IS DISTINCT FROM 'false'::jsonb
       OR (SELECT count(*) FROM public.sitios)<>185
       OR (SELECT count(*) FROM public.fuentes)<>185
       OR (SELECT count(*) FROM public.aportes WHERE estado='aprobado')<>75
       OR (SELECT count(*) FROM public.auditoria WHERE actor=v_revisor AND accion='aprobado')<>75
       OR (SELECT count(*) FROM etl.propuestas WHERE sitio_operativo IS NOT NULL)<>75
       OR (SELECT count(*) FROM public.publicaciones_sitios)<>1 THEN
        RAISE EXCEPTION 'Revision por lote incompatible';
    END IF;
    RAISE NOTICE 'PASS: 75 aprobaciones, 185 sitios operativos de ensayo y ninguna publicacion nueva';

END;
$pruebas$;
-- El llamador conserva el ROLLBACK de la simulacion y comprueba los conteos finales.
