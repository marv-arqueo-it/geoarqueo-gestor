-- ETL-15E: ejecutar exclusivamente dentro de la transacción del laboratorio.
DO $publicacion_documental$
DECLARE
 adm uuid:='00000000-0000-4000-8000-000000000011';
 rev uuid:='00000000-0000-4000-8000-000000000012';
 c record; k record; v jsonb; copia jsonb; territorio jsonb; campos jsonb; origenes jsonb;
 ref text:='Inventario departamental, páginas de ensayo';
 resumen text:='Resumen de ensayo sin ubicaciones.';
BEGIN
 IF has_table_privilege('authenticated','public.publicaciones_documentales','SELECT')
    OR has_table_privilege('service_role','public.publicaciones_documentales','SELECT')
    OR has_table_privilege('authenticated','etl.documentacion_publicable','SELECT')
    OR has_function_privilege('anon','public.exportar_documentacion_autorizada()','EXECUTE')
    OR has_function_privilege('service_role','public.autorizar_publicacion_documental(text,jsonb,jsonb,jsonb,text,text,boolean)','EXECUTE')
    OR NOT has_function_privilege('authenticated','public.previsualizar_publicacion_documental(text)','EXECUTE')
    OR NOT (SELECT relrowsecurity FROM pg_class WHERE oid='public.publicaciones_documentales'::regclass)
 THEN RAISE EXCEPTION 'Permisos documentales incorrectos'; END IF;
 PERFORM set_config('request.jwt.claim.sub','',true);
 BEGIN
   PERFORM public.exportar_documentacion_autorizada();
   RAISE EXCEPTION 'FAIL anonimo' USING ERRCODE='XX000';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',rev::text,true);
 BEGIN
   PERFORM public.listar_publicacion_documental(NULL,0);
   RAISE EXCEPTION 'FAIL revisor' USING ERRCODE='XX000';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',adm::text,true);
 IF public.exportar_documentacion_autorizada() IS DISTINCT FROM '[]'::jsonb
 THEN RAISE EXCEPTION 'La revisión interna creó publicaciones documentales'; END IF;
 SELECT * INTO STRICT c FROM etl.documentacion_publicable ORDER BY sitio_id,clave LIMIT 1;
 SELECT * INTO STRICT k FROM etl.caracteristicas_publicables ORDER BY sitio_id,clave LIMIT 1;
 -- Asegurar ambas copias territoriales de ensayo después de la prueba de revocación ETL-14.
 PERFORM public.autorizar_publicacion_sitio(c.sitio_id,'Territorio de ensayo');
 IF k.sitio_id<>c.sitio_id THEN
   PERFORM public.autorizar_publicacion_sitio(k.sitio_id,'Territorio de ensayo');
 END IF;
 territorio:=public.exportar_sitios_autorizados();
 v:=public.previsualizar_publicacion_documental(c.sitio_id);
 IF v->>'territorio_vigente'<>'true' OR NOT EXISTS (
   SELECT 1 FROM jsonb_array_elements(v->'candidatos') u(x)
   WHERE x->>'clave'=c.clave AND x->>'aporte_id'=c.aporte_id::text)
 THEN RAISE EXCEPTION 'Vista previa incompatible'; END IF;
 v:=public.listar_publicacion_documental('Sacatepéquez',0);
 IF (v->>'total')::integer<1 THEN RAISE EXCEPTION 'Listado vacío'; END IF;
 campos:=jsonb_build_object(c.clave,resumen);
 origenes:=jsonb_build_object(c.clave,c.aporte_id::text);
 BEGIN
   PERFORM public.autorizar_publicacion_documental(c.sitio_id,campos,'{}',origenes,ref,'Ensayo',false);
   RAISE EXCEPTION 'FAIL sin confirmacion' USING ERRCODE='XX000';
 EXCEPTION WHEN raise_exception THEN NULL; END;
 BEGIN
   PERFORM public.autorizar_publicacion_documental(c.sitio_id,
      jsonb_build_object('coordenadas',resumen),'{}',jsonb_build_object('coordenadas',c.aporte_id::text),ref,'Ensayo',true);
   RAISE EXCEPTION 'FAIL clave ajena' USING ERRCODE='XX000';
 EXCEPTION WHEN raise_exception THEN NULL; END;
 BEGIN
   PERFORM public.autorizar_publicacion_documental(c.sitio_id,campos,'{}',
     jsonb_build_object(c.clave,'00000000-0000-0000-0000-000000000000'),ref,'Ensayo',true);
   RAISE EXCEPTION 'FAIL origen no vigente' USING ERRCODE='XX000';
 EXCEPTION WHEN raise_exception THEN NULL; END;
 BEGIN
   PERFORM public.autorizar_publicacion_documental(c.sitio_id,
     jsonb_build_object(c.clave,'Coordenadas 14.123456, -90.123456'),'{}',origenes,ref,'Ensayo',true);
   RAISE EXCEPTION 'FAIL patron sensible' USING ERRCODE='XX000';
 EXCEPTION WHEN raise_exception THEN NULL; END;
 IF public.exportar_documentacion_autorizada() IS DISTINCT FROM '[]'::jsonb
 THEN RAISE EXCEPTION 'Validaciones no fueron atómicas'; END IF;
 PERFORM public.autorizar_publicacion_documental(c.sitio_id,campos,'{}',origenes,ref,'Ensayo explícito',true);
 copia:=jsonb_build_object('id',c.sitio_id,'campos',campos,'caracteristicas','{}'::jsonb,'referencia',ref);
 IF public.exportar_documentacion_autorizada() IS DISTINCT FROM jsonb_build_array(copia)
    OR public.exportar_sitios_autorizados() IS DISTINCT FROM territorio
    OR NOT EXISTS (SELECT 1 FROM public.auditoria WHERE actor=adm AND accion='publicacion_documental_autorizada'
       AND detalle->>'sitio_id'=c.sitio_id)
 THEN RAISE EXCEPTION 'Copia, auditoría o territorio incompatible'; END IF;
 -- Edición del operativo no modifica automáticamente la copia autorizada.
 EXECUTE format('UPDATE public.sitios SET %I=$1 WHERE id=$2',c.clave) USING 'Ensayo posterior',c.sitio_id;
 IF public.exportar_documentacion_autorizada() IS DISTINCT FROM jsonb_build_array(copia)
 THEN RAISE EXCEPTION 'Copia no es independiente'; END IF;
 EXECUTE format('UPDATE public.sitios SET %I=$1 WHERE id=$2',c.clave) USING c.valor,c.sitio_id;
 PERFORM public.revocar_publicacion_documental(c.sitio_id,'Ensayo de revocación documental');
 IF public.exportar_documentacion_autorizada() IS DISTINCT FROM '[]'::jsonb
    OR public.exportar_sitios_autorizados() IS DISTINCT FROM territorio
 THEN RAISE EXCEPTION 'Revocación documental alteró territorio'; END IF;
 PERFORM public.autorizar_publicacion_documental(k.sitio_id,'{}',
   jsonb_build_object(k.clave,k.valor),jsonb_build_object(k.clave,k.aporte_id::text),ref,'Ensayo característica',true);
 copia:=jsonb_build_object('id',k.sitio_id,'campos','{}'::jsonb,
   'caracteristicas',jsonb_build_object(k.clave,k.valor),'referencia',ref);
 IF public.exportar_documentacion_autorizada() IS DISTINCT FROM jsonb_build_array(copia)
 THEN RAISE EXCEPTION 'Característica exportada con datos no permitidos'; END IF;
 PERFORM public.autorizar_publicacion_sitio(k.sitio_id,'Reautorización territorial de ensayo');
 IF public.exportar_documentacion_autorizada() IS DISTINCT FROM '[]'::jsonb
 THEN RAISE EXCEPTION 'La reautorización no invalidó el documento'; END IF;
 PERFORM public.autorizar_publicacion_documental(k.sitio_id,'{}',
   jsonb_build_object(k.clave,k.valor),jsonb_build_object(k.clave,k.aporte_id::text),ref,'Ensayo característica',true);
 PERFORM public.revocar_publicacion_sitio(k.sitio_id,'Revocación territorial de ensayo');
 IF public.exportar_documentacion_autorizada() IS DISTINCT FROM '[]'::jsonb
    OR EXISTS (SELECT 1 FROM public.publicaciones_documentales)
    OR EXISTS (SELECT 1 FROM jsonb_array_elements(public.exportar_sitios_autorizados()) u(x) WHERE x->>'id'=k.sitio_id)
 THEN RAISE EXCEPTION 'Revocación territorial no excluyó documento'; END IF;
 RAISE NOTICE 'PASS: autorizacion documental independiente, campos y origenes validados, auditoria, revocacion y privacidad';
END;
$publicacion_documental$;
