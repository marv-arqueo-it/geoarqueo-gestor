-- SOLO LABORATORIO. Ejecutar dentro de la transaccion de simulacion ETL,
-- antes de su ROLLBACK original. No contiene COMMIT ni cambia el paquete.
DO $pruebas$
DECLARE
    d text;
    e text;
    n integer;
    r jsonb;
    v_aporte uuid;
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
    IF r->'apto' IS DISTINCT FROM 'true'::jsonb
       OR r->'propuestas_creadas' IS DISTINCT FROM '0'::jsonb
       OR (SELECT count(*) FROM etl.propuestas) <> 0 THEN
        RAISE EXCEPTION 'Simulacion bloqueada: %', r;
    END IF;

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
    FROM etl.propuestas p ORDER BY p.id_ficha LIMIT 1;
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
    IF (SELECT count(*) FROM public.sitios) <> 111
       OR (SELECT count(*) FROM public.fuentes) <> 111
       OR (SELECT count(*) FROM public.publicaciones_sitios) <> 1
       OR (SELECT count(*) FROM public.aportes WHERE estado='pendiente') <> n-1
       OR NOT EXISTS (SELECT 1 FROM public.auditoria
                      WHERE aporte_id=v_aporte AND actor=v_revisor AND accion='aprobado') THEN
        RAISE EXCEPTION 'Revision independiente incompatible';
    END IF;
    RAISE NOTICE 'PASS: revision independiente, fuente, auditoria y ninguna publicacion nueva';
END;
$pruebas$;
-- El llamador conserva el ROLLBACK de la simulacion y comprueba los conteos finales.
