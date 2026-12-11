-- Ejecutar completo en SQL Editor privilegiado, después de migración 004.
-- Preferir instancia de pruebas. No deja cambios en las tablas.
DO $test$
DECLARE c uuid; r uuid; sid text; a uuid; b uuid; ns uuid; nuevo text; marca text:='QA_TRANSACCIONAL_'||gen_random_uuid(); original text; propuesta text;
BEGIN
 SELECT id INTO c FROM public.perfiles WHERE rol='colaborador' ORDER BY id LIMIT 1;
 SELECT id INTO r FROM public.perfiles WHERE rol='revisor' ORDER BY id LIMIT 1;
 SELECT id,municipio INTO sid,original FROM public.sitios ORDER BY id LIMIT 1;
 IF c IS NULL OR r IS NULL OR sid IS NULL THEN RAISE EXCEPTION 'Faltan cuentas o sitios'; END IF;
 propuesta:=marca;
 BEGIN
 SET LOCAL ROLE authenticated;
 PERFORM set_config('request.jwt.claim.sub',c::text,true);
 PERFORM set_config('request.jwt.claims',json_build_object('sub',c,'role','authenticated')::text,true);
 a:=public.crear_aporte(sid,'municipio',propuesta,marca,NULL);
 b:=public.crear_aporte(sid,'municipio',marca||'_2',marca,NULL);
 ns:=public.proponer_sitio(marca,'Guatemala',NULL,marca,NULL);
 BEGIN PERFORM public.revisar_aporte(a,'aprobado','QA'); RAISE EXCEPTION 'FAIL colaborador'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN INSERT INTO public.aportes(sitio_id,campo,valor,fuente) VALUES(sid,'municipio','{}',marca); RAISE EXCEPTION 'FAIL inserción directa'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',r::text,true);
 PERFORM set_config('request.jwt.claims',json_build_object('sub',r,'role','authenticated')::text,true);
 PERFORM public.revisar_aporte(a,'aprobado','QA reversible');
 IF NOT EXISTS(SELECT 1 FROM public.sitios WHERE id=sid AND municipio=propuesta) OR NOT EXISTS(SELECT 1 FROM public.auditoria WHERE aporte_id=a AND accion='aprobado' AND actor=r) THEN RAISE EXCEPTION 'FAIL aprobación o auditoría'; END IF;
 BEGIN PERFORM public.revisar_aporte(b,'aprobado','QA conflicto'); RAISE EXCEPTION 'FAIL conflicto'; EXCEPTION WHEN serialization_failure THEN NULL; END;
 PERFORM public.revisar_aporte(ns,'aprobado','QA reversible');
 SELECT id INTO nuevo FROM public.sitios WHERE nombre=marca;
 IF nuevo IS NULL OR NOT EXISTS(SELECT 1 FROM public.fuentes WHERE sitio_id=nuevo AND referencia=marca) THEN RAISE EXCEPTION 'FAIL nuevo sitio o fuente'; END IF;
 RAISE SQLSTATE 'ZT001' USING MESSAGE='Revertir pruebas';
 EXCEPTION WHEN SQLSTATE 'ZT001' THEN
 RAISE NOTICE 'PASS aprobación, auditoría, conflicto, permisos y nuevo sitio; cambios revertidos';
 END;
 IF (SELECT municipio FROM public.sitios WHERE id=sid) IS DISTINCT FROM original OR EXISTS(SELECT 1 FROM public.aportes WHERE fuente=marca) OR EXISTS(SELECT 1 FROM public.sitios WHERE nombre=marca) THEN RAISE EXCEPTION 'FAIL reversión'; END IF;
END $test$;
