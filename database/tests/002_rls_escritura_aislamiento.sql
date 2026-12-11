-- Ejecutar completo en SQL Editor privilegiado. No ejecutar fragmentos.
-- Simula JWT de cuentas existentes; complementa, no sustituye, pruebas API reales.
-- Sustituir los cuatro UUID antes de ejecutar. No usar cuentas reales de terceros.
BEGIN;
CREATE TEMP TABLE rls_test_config (a uuid,b uuid,r uuid,adm uuid,site text,marker text);
INSERT INTO rls_test_config VALUES ('UUID_A','UUID_B','UUID_REVISOR','UUID_ADMIN', (SELECT id FROM public.sitios ORDER BY id LIMIT 1), 'RLS_TEST_'||gen_random_uuid());
DO $$
DECLARE c record;
BEGIN
 SELECT * INTO c FROM rls_test_config;
 IF c.site IS NULL OR (SELECT count(DISTINCT x) FROM unnest(ARRAY[c.a,c.b,c.r,c.adm]) x)<>4 OR
 (SELECT count(*) FROM public.perfiles WHERE (id IN(c.a,c.b) AND rol='colaborador') OR (id=c.r AND rol='revisor') OR (id=c.adm AND rol='administrador'))<>4 THEN
 RAISE EXCEPTION 'Configuración de cuentas incorrecta';
 END IF;
END $$;
GRANT SELECT ON rls_test_config TO authenticated;
SET LOCAL ROLE authenticated;
DO $$
DECLARE c record; u uuid; n integer; denied boolean; aid uuid; bid uuid;
BEGIN
 SELECT * INTO c FROM rls_test_config;
 FOREACH u IN ARRAY ARRAY[c.a,c.b,c.r,c.adm] LOOP
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 PERFORM set_config('request.jwt.claims',json_build_object('sub',u,'role','authenticated')::text,true);
 IF auth.uid() IS DISTINCT FROM u OR public.mi_rol() IS NULL THEN RAISE EXCEPTION 'Identidad incorrecta'; END IF;
 -- Subtransacciones: si una escritura inesperadamente funciona, abortar toda la prueba.
 BEGIN UPDATE public.sitios SET nombre=nombre WHERE id=c.site; RAISE EXCEPTION 'FAIL UPDATE sitios'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN DELETE FROM public.sitios WHERE id=c.site; RAISE EXCEPTION 'FAIL DELETE sitios'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN INSERT INTO public.aportes(sitio_id,campo,valor,fuente,autor) VALUES(c.site,'municipio','{"valor":"PRUEBA"}',c.marker,c.b); RAISE EXCEPTION 'FAIL autor explícito'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN INSERT INTO public.aportes(sitio_id,campo,valor,fuente,estado) VALUES(c.site,'municipio','{"valor":"PRUEBA"}',c.marker,'aprobado'); RAISE EXCEPTION 'FAIL estado explícito'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 IF u IN(c.a,c.b) THEN
 INSERT INTO public.aportes(sitio_id,campo,valor,fuente) VALUES(c.site,'municipio','{"valor":"PRUEBA NO PUBLICAR"}',c.marker) RETURNING id INTO aid;
 IF NOT EXISTS(SELECT 1 FROM public.aportes WHERE id=aid AND autor=u AND estado='pendiente') THEN RAISE EXCEPTION 'FAIL aporte propio'; END IF;
 END IF;
 BEGIN UPDATE public.aportes SET estado='aprobado' WHERE fuente=c.marker; RAISE EXCEPTION 'FAIL UPDATE aportes'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN DELETE FROM public.aportes WHERE fuente=c.marker; RAISE EXCEPTION 'FAIL DELETE aportes'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 END LOOP;
 FOREACH u IN ARRAY ARRAY[c.a,c.b,c.r,c.adm] LOOP
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 PERFORM set_config('request.jwt.claims',json_build_object('sub',u,'role','authenticated')::text,true);
 SELECT count(*) INTO n FROM public.aportes WHERE fuente=c.marker;
 IF u IN(c.a,c.b) THEN
 IF n<>1 OR EXISTS(SELECT 1 FROM public.aportes WHERE fuente=c.marker AND autor<>u) THEN RAISE EXCEPTION 'FAIL aislamiento colaborador'; END IF;
 ELSE
 IF n<>2 THEN RAISE EXCEPTION 'FAIL lectura revisor/admin'; END IF;
 END IF;
 END LOOP;
 RAISE NOTICE 'PASS escritura restringida e aislamiento de aportes (4 roles)';
END $$;
RESET ROLE;
ROLLBACK;
