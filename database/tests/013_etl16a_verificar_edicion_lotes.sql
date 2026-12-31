-- ETL-16A: ensayar solo dentro de la transacción del laboratorio.
DO $edicion_lotes$
DECLARE
 adm uuid:='00000000-0000-4000-8000-000000000011';
 rev uuid:='00000000-0000-4000-8000-000000000012';
 c record; k record; otro text; aporte uuid; v jsonb; w jsonb;
 a jsonb; b jsonb; lote jsonb; malo jsonb; r jsonb; territorio jsonb;
 previo integer; nombre_anterior text;
BEGIN
 IF has_function_privilege('anon','public.autorizar_lote_documental_publico(jsonb,boolean)','EXECUTE')
    OR has_function_privilege('service_role','public.informe_calidad_departamental(text,integer)','EXECUTE')
    OR has_table_privilege('authenticated','etl.alertas_calidad_departamental','SELECT')
    OR NOT has_function_privilege('authenticated','public.autorizar_lote_documental_publico(jsonb,boolean)','EXECUTE')
 THEN RAISE EXCEPTION 'Permisos ETL-16A incorrectos'; END IF;
 PERFORM set_config('request.jwt.claim.sub','',true);
 BEGIN
   PERFORM public.informe_calidad_departamental(NULL,0);
   RAISE EXCEPTION 'FAIL anonimo' USING ERRCODE='XX000';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',rev::text,true);
 BEGIN
   PERFORM public.autorizar_lote_documental_publico('[]',true);
   RAISE EXCEPTION 'FAIL revisor' USING ERRCODE='XX000';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',adm::text,true);
 SELECT d.* INTO STRICT c FROM etl.documentacion_publicable d JOIN public.sitios s ON s.id=d.sitio_id
 WHERE s.departamento='Sacatepéquez' AND NOT etl.nombre_requiere_revision(s.nombre)
 ORDER BY d.sitio_id,d.clave LIMIT 1;
 SELECT id INTO STRICT otro FROM public.sitios
 WHERE departamento='Sacatepéquez' AND id<>c.sitio_id AND region IS NULL AND NOT etl.nombre_requiere_revision(nombre)
 ORDER BY id LIMIT 1;
 aporte:=public.crear_aporte(otro,'region','Región de ensayo documental','Fuente de ensayo',NULL);
 PERFORM set_config('request.jwt.claim.sub',rev::text,true);
 PERFORM public.revisar_aporte(aporte,'aprobado','Contraste sintético de laboratorio');
 PERFORM set_config('request.jwt.claim.sub',adm::text,true);
 SELECT * INTO STRICT k FROM etl.documentacion_publicable WHERE sitio_id=otro AND clave='region';
 PERFORM public.autorizar_publicacion_sitio(c.sitio_id,'Copia territorial de ensayo');
 PERFORM public.autorizar_publicacion_sitio(k.sitio_id,'Copia territorial de ensayo');
 territorio:=public.exportar_sitios_autorizados();
 v:=public.previsualizar_publicacion_documental(c.sitio_id);
 w:=public.previsualizar_publicacion_documental(k.sitio_id);
 IF v->>'version_copia' IS NULL OR v->'origenes_copia' IS DISTINCT FROM '{}'::jsonb
    OR w->>'version_copia' IS NULL THEN RAISE EXCEPTION 'Versión inicial inválida'; END IF;
 a:=jsonb_build_object('id',c.sitio_id,'campos',jsonb_build_object(c.clave,'Resumen documental de ensayo'),
    'caracteristicas','{}'::jsonb,'origenes',jsonb_build_object(c.clave,c.aporte_id::text),
    'referencia','Inventario de ensayo, p. 1','justificacion','Ensayo de laboratorio','version_copia',v->>'version_copia');
 b:=jsonb_build_object('id',k.sitio_id,'campos',jsonb_build_object(k.clave,'Región de ensayo documental'),
    'caracteristicas','{}'::jsonb,'origenes',jsonb_build_object(k.clave,k.aporte_id::text),
    'referencia','Inventario de ensayo, p. 2','justificacion','Ensayo de laboratorio','version_copia',w->>'version_copia');
 lote:=CASE WHEN c.sitio_id<k.sitio_id THEN jsonb_build_array(a,b) ELSE jsonb_build_array(b,a) END;
 malo:=jsonb_set(lote,'{1,referencia}','"Autorizo"'::jsonb);
 SELECT count(*) INTO previo FROM public.auditoria WHERE accion='publicacion_documental_autorizada';
 BEGIN
   PERFORM public.autorizar_lote_documental_publico(malo,true);
   RAISE EXCEPTION 'FAIL marcador de prueba' USING ERRCODE='XX000';
 EXCEPTION WHEN raise_exception THEN NULL; END;
 IF public.exportar_documentacion_autorizada() IS DISTINCT FROM '[]'::jsonb
    OR (SELECT count(*) FROM public.auditoria WHERE accion='publicacion_documental_autorizada')<>previo
 THEN RAISE EXCEPTION 'Lote inválido dejó decisiones parciales'; END IF;
 BEGIN
   PERFORM public.autorizar_lote_documental_publico(lote,false);
   RAISE EXCEPTION 'FAIL sin confirmacion' USING ERRCODE='XX000';
 EXCEPTION WHEN raise_exception THEN NULL; END;
 BEGIN
   PERFORM public.autorizar_lote_documental_publico(jsonb_build_array(a,a),true);
   RAISE EXCEPTION 'FAIL duplicado' USING ERRCODE='XX000';
 EXCEPTION WHEN raise_exception THEN NULL; END;
 r:=public.autorizar_lote_documental_publico(lote,true);
 IF r->'autorizadas' IS DISTINCT FROM '2'::jsonb OR jsonb_array_length(public.exportar_documentacion_autorizada())<>2
    OR public.exportar_sitios_autorizados() IS DISTINCT FROM territorio THEN RAISE EXCEPTION 'Lote incorrecto'; END IF;
 v:=public.previsualizar_publicacion_documental(c.sitio_id);
 IF v->'origenes_copia' IS DISTINCT FROM a->'origenes'
    OR v->'copia'->'campos' IS DISTINCT FROM a->'campos'
    OR v->>'version_copia' IS NOT DISTINCT FROM a->>'version_copia'
 THEN RAISE EXCEPTION 'Precarga o versión incorrecta'; END IF;
 BEGIN
   PERFORM public.autorizar_lote_documental_publico(jsonb_build_array(a),true);
   RAISE EXCEPTION 'FAIL edicion desactualizada' USING ERRCODE='XX000';
 EXCEPTION WHEN serialization_failure THEN NULL; END;
 a:=jsonb_set(a,'{version_copia}',to_jsonb(v->>'version_copia'));
 a:=jsonb_set(a,'{campos}',jsonb_build_object(c.clave,'Resumen actualizado tras contraste'));
 PERFORM public.autorizar_lote_documental_publico(jsonb_build_array(a),true);
 IF (SELECT contenido->'campos' FROM public.publicaciones_documentales WHERE sitio_id=c.sitio_id)
      IS DISTINCT FROM a->'campos' THEN RAISE EXCEPTION 'Edición no registrada'; END IF;
 SELECT nombre INTO nombre_anterior FROM public.sitios WHERE id=c.sitio_id;
 UPDATE public.sitios SET nombre=repeat('Texto de ensayo ',10)||chr(10)||'No es nombre' WHERE id=c.sitio_id;
 r:=public.informe_calidad_departamental('Sacatepéquez',0);
 IF NOT EXISTS(SELECT 1 FROM etl.alertas_calidad_departamental WHERE sitio_id=c.sitio_id AND control='NOMBRE_REVISAR')
    OR NOT EXISTS(SELECT 1 FROM etl.alertas_calidad_departamental WHERE sitio_id=c.sitio_id AND control='NOMBRE_PUBLICO_DIFIERE')
    OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r->'alertas') u(x) WHERE x->>'sitio_id'=c.sitio_id AND x->>'nombre'='[Nombre requiere contraste]')
    OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r->'departamentos') u(x)
       WHERE x->>'departamento'='Sacatepéquez' AND (x->>'sitios')::integer=75 AND (x->>'documentales_autorizadas')::integer=2)
 THEN RAISE EXCEPTION 'Diagnóstico de calidad incorrecto'; END IF;
 UPDATE public.sitios SET nombre=nombre_anterior WHERE id=c.sitio_id;
 UPDATE public.sitios SET nombre=nombre_anterior WHERE id=k.sitio_id;
 IF (SELECT count(*) FROM etl.alertas_calidad_departamental WHERE sitio_id IN (c.sitio_id,k.sitio_id) AND control='NOMBRE_REPETIDO')<>2
 THEN RAISE EXCEPTION 'Coincidencias nominales no detectadas'; END IF;
 IF jsonb_array_length(public.exportar_documentacion_autorizada())<>2 THEN RAISE EXCEPTION 'Diagnóstico cambió publicaciones'; END IF;
 RAISE NOTICE 'PASS: lote explícito atómico, edición con versión, bloqueo de texto de prueba, permisos y alertas de calidad';
END;
$edicion_lotes$;
