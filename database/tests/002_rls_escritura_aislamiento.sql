-- Ejecutar todo el bloque DO. Sin tablas temporales. Datos de prueba revertidos.
-- Ejecutar desde SQL Editor privilegiado; preferir entorno de pruebas.
DO $test$
DECLARE
 v_a uuid; v_b uuid; v_r uuid; v_adm uuid;
 v_site text; v_marker text := 'RLS_TEST_'||gen_random_uuid();
 u uuid; n integer; aid uuid;
BEGIN
 IF (SELECT count(*) FROM public.perfiles WHERE rol='colaborador')<>2
 OR (SELECT count(*) FROM public.perfiles WHERE rol='revisor')<>1
 OR (SELECT count(*) FROM public.perfiles WHERE rol='administrador')<>1 THEN
 RAISE EXCEPTION 'Se requieren exactamente dos colaboradores, un revisor y un administrador de prueba';
 END IF;
 SELECT id INTO v_a FROM public.perfiles WHERE rol='colaborador' ORDER BY id LIMIT 1;
 SELECT id INTO v_b FROM public.perfiles WHERE rol='colaborador' ORDER BY id OFFSET 1 LIMIT 1;
 SELECT id INTO v_r FROM public.perfiles WHERE rol='revisor';
 SELECT id INTO v_adm FROM public.perfiles WHERE rol='administrador';
 SELECT id INTO v_site FROM public.sitios ORDER BY id LIMIT 1;
 IF v_site IS NULL THEN RAISE EXCEPTION 'Inventario vacío'; END IF;
 BEGIN
 SET LOCAL ROLE authenticated;
 IF current_user <> 'authenticated' THEN RAISE EXCEPTION 'Rol incorrecto'; END IF;
 FOREACH u IN ARRAY ARRAY[v_a,v_b,v_r,v_adm] LOOP
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 PERFORM set_config('request.jwt.claims',json_build_object('sub',u,'role','authenticated')::text,true);
 IF auth.uid() IS DISTINCT FROM u OR public.mi_rol() IS NULL THEN RAISE EXCEPTION 'Identidad incorrecta'; END IF;
 -- Subtransacciones: si una escritura inesperadamente funciona, abortar toda la prueba.
 BEGIN UPDATE public.sitios SET nombre=nombre WHERE id=v_site; RAISE EXCEPTION 'FAIL UPDATE sitios'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN DELETE FROM public.sitios WHERE id=v_site; RAISE EXCEPTION 'FAIL DELETE sitios'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN INSERT INTO public.aportes(sitio_id,campo,valor,fuente,autor) VALUES(v_site,'municipio','{"valor":"PRUEBA"}',v_marker,v_b); RAISE EXCEPTION 'FAIL autor explícito'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN INSERT INTO public.aportes(sitio_id,campo,valor,fuente,estado) VALUES(v_site,'municipio','{"valor":"PRUEBA"}',v_marker,'aprobado'); RAISE EXCEPTION 'FAIL estado explícito'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 IF u IN(v_a,v_b) THEN
 INSERT INTO public.aportes(sitio_id,campo,valor,fuente) VALUES(v_site,'municipio','{"valor":"PRUEBA NO PUBLICAR"}',v_marker) RETURNING id INTO aid;
 IF NOT EXISTS(SELECT 1 FROM public.aportes WHERE id=aid AND autor=u AND estado='pendiente') THEN RAISE EXCEPTION 'FAIL aporte propio'; END IF;
 END IF;
 BEGIN UPDATE public.aportes SET estado='aprobado' WHERE fuente=v_marker; RAISE EXCEPTION 'FAIL UPDATE aportes'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN DELETE FROM public.aportes WHERE fuente=v_marker; RAISE EXCEPTION 'FAIL DELETE aportes'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 END LOOP;
 FOREACH u IN ARRAY ARRAY[v_a,v_b,v_r,v_adm] LOOP
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 PERFORM set_config('request.jwt.claims',json_build_object('sub',u,'role','authenticated')::text,true);
 SELECT count(*) INTO n FROM public.aportes WHERE fuente=v_marker;
 IF u IN(v_a,v_b) THEN
 IF n<>1 OR EXISTS(SELECT 1 FROM public.aportes WHERE fuente=v_marker AND autor<>u) THEN RAISE EXCEPTION 'FAIL aislamiento colaborador'; END IF;
 ELSE
 IF n<>2 THEN RAISE EXCEPTION 'FAIL lectura revisor/admin'; END IF;
 END IF;
 END LOOP;

 -- Excepción deliberada: revierte toda la subtransacción incluso si se ejecuta solo DO.
 RAISE SQLSTATE 'ZT001' USING MESSAGE='Rollback de pruebas exitosas';
 EXCEPTION WHEN SQLSTATE 'ZT001' THEN
 RAISE NOTICE 'PASS escritura restringida e aislamiento de aportes (4 cuentas); cambios revertidos';
 END;
END $test$;
