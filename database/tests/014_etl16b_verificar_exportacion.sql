-- Solo dentro del laboratorio y la transacción de prueba.
DO $exportador$
DECLARE
 adm uuid:='00000000-0000-4000-8000-000000000011';
 rev uuid:='00000000-0000-4000-8000-000000000012';
 exp uuid:='00000000-0000-4000-8000-000000000099';
 otro uuid:='00000000-0000-4000-8000-000000000098';
 r jsonb; t jsonb; d jsonb; sid text; anterior jsonb; a integer;
BEGIN
 IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname IN ('anon','authenticated','service_role')
   AND (has_schema_privilege(rolname,'etl','USAGE')
     OR has_table_privilege(rolname,'etl.exportadores_geoportal','SELECT,INSERT,UPDATE,DELETE')
     OR has_function_privilege(rolname,'etl.copia_territorial_publica()','EXECUTE')))
    OR has_function_privilege('anon','public.exportar_geoportal_sincronizado()','EXECUTE')
    OR has_function_privilege('service_role','public.exportar_geoportal_sincronizado()','EXECUTE')
    OR NOT has_function_privilege('authenticated','public.exportar_geoportal_sincronizado()','EXECUTE')
    OR NOT (SELECT relrowsecurity FROM pg_class WHERE oid='etl.exportadores_geoportal'::regclass)
 THEN RAISE EXCEPTION 'Permisos de exportación incorrectos'; END IF;
 INSERT INTO auth.users(id) VALUES(exp),(otro);
 PERFORM set_config('request.jwt.claim.sub',adm::text,true);
 t:=public.exportar_sitios_autorizados();
 d:=public.exportar_documentacion_autorizada();
 IF jsonb_array_length(t) NOT BETWEEN 75 AND 76 OR jsonb_array_length(d)<>2 THEN
    RAISE EXCEPTION 'Inventario de prueba incorrecto'; END IF;
 SELECT count(*) INTO a FROM public.auditoria;
 -- Ni un administrador, ni un revisor, ni un usuario sin permiso de exportación.
 FOR sid IN SELECT unnest(ARRAY['',adm::text,rev::text,exp::text,otro::text]) LOOP
   PERFORM set_config('request.jwt.claim.sub',sid,true);
   BEGIN
     PERFORM public.exportar_geoportal_sincronizado();
     RAISE EXCEPTION 'FAIL acceso no autorizado' USING ERRCODE='XX000';
   EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 END LOOP;
 INSERT INTO etl.exportadores_geoportal(usuario_id) VALUES(exp);
 PERFORM set_config('request.jwt.claim.sub',exp::text,true);
 IF public.mi_rol() IS NOT NULL THEN RAISE EXCEPTION 'El exportador tiene perfil operativo'; END IF;
 r:=public.exportar_geoportal_sincronizado();
 IF r IS DISTINCT FROM jsonb_build_object('version',1,'territorial',t,'documental',d)
    OR r IS DISTINCT FROM public.exportar_geoportal_sincronizado()
    OR (SELECT count(*) FROM public.auditoria)<>a THEN
    RAISE EXCEPTION 'Instantánea no coincide o alteró registros'; END IF;
 BEGIN
   PERFORM public.exportar_sitios_autorizados();
   RAISE EXCEPTION 'FAIL permisos de administrador' USING ERRCODE='XX000';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN
   PERFORM public.informe_calidad_departamental(NULL,0);
   RAISE EXCEPTION 'FAIL acceso a calidad' USING ERRCODE='XX000';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 UPDATE etl.exportadores_geoportal SET activo=false WHERE usuario_id=exp;
 BEGIN
   PERFORM public.exportar_geoportal_sincronizado();
   RAISE EXCEPTION 'FAIL exportador desactivado' USING ERRCODE='XX000';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 UPDATE etl.exportadores_geoportal SET activo=true WHERE usuario_id=exp;
 SELECT sitio_id,contenido INTO STRICT sid,anterior FROM public.publicaciones_documentales ORDER BY sitio_id LIMIT 1;
 -- Copia antigua con un texto de prueba: bloquea toda la sincronización, sin exponer valores.
 UPDATE public.publicaciones_documentales SET contenido=jsonb_set(contenido,'{referencia}','"Autorizo"'::jsonb) WHERE sitio_id=sid;
 BEGIN
   PERFORM public.exportar_geoportal_sincronizado();
   RAISE EXCEPTION 'FAIL marcador de prueba' USING ERRCODE='XX000';
 EXCEPTION WHEN raise_exception THEN NULL; END;
 UPDATE public.publicaciones_documentales SET contenido=anterior||'{"privado":"no exportar"}'::jsonb WHERE sitio_id=sid;
 BEGIN
   PERFORM public.exportar_geoportal_sincronizado();
   RAISE EXCEPTION 'FAIL campo ajeno' USING ERRCODE='XX000';
 EXCEPTION WHEN raise_exception THEN NULL; END;
 UPDATE public.publicaciones_documentales SET contenido=anterior WHERE sitio_id=sid;
 PERFORM set_config('request.jwt.claim.sub',adm::text,true);
 PERFORM public.revocar_publicacion_documental(sid,'Ensayo de revocación');
 d:=public.exportar_documentacion_autorizada();
 PERFORM set_config('request.jwt.claim.sub',exp::text,true);
 r:=public.exportar_geoportal_sincronizado();
 IF jsonb_array_length(r->'documental')<>1 OR r->'documental' IS DISTINCT FROM d OR r->'territorial' IS DISTINCT FROM t THEN
   RAISE EXCEPTION 'Revocación documental no reflejada'; END IF;
 -- Aunque se incluya por error una cuenta con perfil, sigue bloqueada.
 INSERT INTO etl.exportadores_geoportal(usuario_id) VALUES(adm);
 PERFORM set_config('request.jwt.claim.sub',adm::text,true);
 BEGIN
   PERFORM public.exportar_geoportal_sincronizado();
   RAISE EXCEPTION 'FAIL administrador en lista' USING ERRCODE='XX000';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 RAISE NOTICE 'PASS: exportador aislado, instantánea mínima, bloqueo de marcadores, revocación y permisos';
END;
$exportador$;
