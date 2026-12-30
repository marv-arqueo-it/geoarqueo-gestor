-- ETL-15D: comprobar agrupacion por ficha sin modificar el protocolo de 016.
DO $agrupacion$
DECLARE
 d text:='Sacatepéquez'; e text:='20261219_220743_885477';
 adm uuid:='00000000-0000-4000-8000-000000000011';
 rev uuid:='00000000-0000-4000-8000-000000000012';
 r jsonb; tradicional jsonb; elegida jsonb; copia jsonb;
 fichas integer; total integer; acumulado integer:=0; i integer; n integer;
 vistos text[]:=ARRAY[]::text[]; claves text[]; ids uuid[]; fid text;
BEGIN
 IF has_function_privilege('anon','public.listar_etl_documentacion_ficha(text,text,text,integer)','EXECUTE')
    OR has_function_privilege('service_role','public.listar_etl_documentacion_ficha(text,text,text,integer)','EXECUTE')
    OR NOT has_function_privilege('authenticated','public.listar_etl_documentacion_ficha(text,text,text,integer)','EXECUTE')
 THEN RAISE EXCEPTION 'Permisos de lista por ficha incorrectos'; END IF;
 PERFORM set_config('request.jwt.claim.sub','',true);
 BEGIN
   PERFORM public.listar_etl_documentacion_ficha('revisar',d,e,0);
   RAISE EXCEPTION 'FAIL anonimo listado por ficha' USING ERRCODE='XX000';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',rev::text,true);
 BEGIN
   PERFORM public.listar_etl_documentacion_ficha('proponer',d,e,0);
   RAISE EXCEPTION 'FAIL revisor lista de preparacion' USING ERRCODE='XX000';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',adm::text,true);
 tradicional:=public.listar_etl_documentacion('proponer',d,e,0);
 r:=public.listar_etl_documentacion_ficha('proponer',d,e,0);
 fichas:=(r->>'total')::integer;
 total:=(r->>'total_campos')::integer;
 IF fichas NOT BETWEEN 1 AND 75 OR total IS DISTINCT FROM (tradicional->>'total')::integer
    OR (r->>'limite')::integer<>1 THEN RAISE EXCEPTION 'Conteos agrupados incompatibles'; END IF;
 FOR i IN 0..fichas-1 LOOP
   r:=public.listar_etl_documentacion_ficha('proponer',d,e,i);
   fid:=r->'ficha'->>'id_ficha';
   n:=jsonb_array_length(r->'fichas');
   IF fid IS NULL OR fid=ANY(vistos) OR n NOT BETWEEN 1 AND 14
     OR n IS DISTINCT FROM (r->'ficha'->>'campos')::integer
     OR EXISTS(SELECT 1 FROM jsonb_array_elements(r->'fichas') u(x)
        WHERE x->>'id_ficha' IS DISTINCT FROM fid OR x->>'sitio_id' IS DISTINCT FROM r->'ficha'->>'sitio_id')
     OR (SELECT count(DISTINCT x->>'clave') FROM jsonb_array_elements(r->'fichas') u(x))<>n
     THEN RAISE EXCEPTION 'Ficha partida, duplicada o mezclada'; END IF;
   acumulado:=acumulado+n;
   vistos:=array_append(vistos,fid);
   IF elegida IS NULL AND n>=2 THEN elegida:=r; END IF;
 END LOOP;
 IF acumulado<>total OR elegida IS NULL THEN RAISE EXCEPTION 'Cobertura agrupada incorrecta'; END IF;
 r:=public.listar_etl_documentacion_ficha('proponer',d,e,fichas);
 IF jsonb_array_length(r->'fichas')<>0 THEN RAISE EXCEPTION 'Fuera de pagina incorrecto'; END IF;
 SELECT jsonb_agg(contenido ORDER BY sitio_id) INTO copia FROM public.publicaciones_sitios;
 fid:=elegida->'ficha'->>'id_ficha';
 SELECT array_agg(x->>'clave' ORDER BY x->>'clave') INTO claves FROM jsonb_array_elements(elegida->'fichas') u(x);
 n:=cardinality(claves);
 r:=public.proponer_lote_documental(d,e,claves);
 IF r->'procesadas' IS DISTINCT FROM to_jsonb(n) THEN RAISE EXCEPTION 'Propuesta agrupada incorrecta'; END IF;
 r:=public.listar_etl_documentacion_ficha('revisar',d,e,0);
 IF (r->>'total')::integer<>0 THEN RAISE EXCEPTION 'Autor visualiza propuestas propias'; END IF;
 PERFORM set_config('request.jwt.claim.sub',rev::text,true);
 r:=public.listar_etl_documentacion_ficha('revisar',d,e,0);
 IF (r->>'total')::integer<>1 OR (r->>'total_campos')::integer<>n
    OR r->'ficha'->>'id_ficha' IS DISTINCT FROM fid OR jsonb_array_length(r->'fichas')<>n
    THEN RAISE EXCEPTION 'Bandeja del revisor no agrupa la misma ficha'; END IF;
 SELECT array_agg((x->>'aporte_id')::uuid ORDER BY x->>'aporte_id') INTO ids
   FROM jsonb_array_elements(r->'fichas') u(x);
 PERFORM public.revisar_lote_documental(d,e,ids[1:1],'aprobado','Ensayo local de decision parcial');
 r:=public.listar_etl_documentacion_ficha('revisar',d,e,0);
 IF (r->>'total_campos')::integer<>n-1 OR r->'ficha'->>'id_ficha' IS DISTINCT FROM fid
    THEN RAISE EXCEPTION 'Revision parcial no conserva ficha'; END IF;
 PERFORM public.revisar_lote_documental(d,e,ids[2:n],'aprobado','Ensayo local de revision completa');
 r:=public.listar_etl_documentacion_ficha('revisar',d,e,0);
 IF (r->>'total')::integer<>0
    OR (SELECT count(*) FROM public.aportes WHERE id=ANY(ids) AND estado='aprobado' AND revisor=rev)<>n
    OR (SELECT count(*) FROM public.auditoria WHERE aporte_id=ANY(ids) AND actor=rev AND accion='aprobado')<>n
    OR (SELECT jsonb_agg(contenido ORDER BY sitio_id) FROM public.publicaciones_sitios) IS DISTINCT FROM copia
 THEN RAISE EXCEPTION 'Decision agrupada o copia publica incompatible'; END IF;
 RAISE NOTICE 'PASS: % fichas agrupan % candidatos sin duplicados; revision parcial y completa, auditoria y publicacion intacta',fichas,total;
END;
$agrupacion$;
