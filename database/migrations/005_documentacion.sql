BEGIN;
CREATE FUNCTION public.proponer_documentacion(p_sitio text,p_campo text,p_tipo text,p_estado text,p_evidencia text,p_fuente text,p_pagina text DEFAULT NULL) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v jsonb; b jsonb; i uuid;
BEGIN
 IF auth.uid() IS NULL OR public.mi_rol() IS NULL THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_campo IS NULL OR p_campo NOT IN ('fuente','caracteristica') OR p_fuente IS NULL OR length(trim(p_fuente)) NOT BETWEEN 1 AND 2000 OR length(coalesce(p_pagina,''))>100 OR NOT EXISTS(SELECT 1 FROM public.sitios WHERE id=p_sitio) THEN RAISE EXCEPTION 'Datos inválidos'; END IF;
 IF p_campo='caracteristica' THEN
 IF p_tipo IS NULL OR p_tipo NOT IN ('monumentos','juego_pelota','edificios','arte_rupestre','plazas') OR p_estado IS NULL OR p_estado NOT IN ('documentado','no_identificado','sin_informacion','destruccion_reportada','revision_requerida') OR p_evidencia IS NULL OR length(trim(p_evidencia)) NOT BETWEEN 1 AND 10000 THEN RAISE EXCEPTION 'Característica inválida'; END IF;
 SELECT jsonb_build_object('estado',estado,'evidencia',evidencia) INTO b FROM public.sitios_caracteristicas WHERE sitio_id=p_sitio AND tipo=p_tipo;
 v:=jsonb_build_object('tipo',p_tipo,'estado',p_estado,'evidencia',trim(p_evidencia),'base',b);
 ELSE
 v:=jsonb_build_object('referencia',trim(p_fuente));
 END IF;
 INSERT INTO public.aportes(sitio_id,autor,campo,valor,fuente,pagina) VALUES(p_sitio,auth.uid(),p_campo,v,trim(p_fuente),nullif(trim(p_pagina),'')) RETURNING id INTO i;
 RETURN i;
END $$;
REVOKE ALL ON FUNCTION public.proponer_documentacion(text,text,text,text,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.proponer_documentacion(text,text,text,text,text,text,text) TO authenticated;
CREATE OR REPLACE FUNCTION public.revisar_aporte(p_id uuid,p_decision text,p_observacion text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE a public.aportes%ROWTYPE; s public.sitios%ROWTYPE; v_site_id text; v_car jsonb; v_actual text; v_nuevo text; v_actor uuid:=auth.uid();
BEGIN
 IF v_actor IS NULL OR coalesce(public.mi_rol(),'') NOT IN ('revisor','administrador') THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_decision IS NULL OR p_decision NOT IN ('aprobado','rechazado') OR p_observacion IS NULL OR length(trim(p_observacion)) NOT BETWEEN 1 AND 2000 THEN RAISE EXCEPTION 'Decisión o justificación inválida'; END IF;
 SELECT * INTO a FROM public.aportes WHERE id=p_id FOR UPDATE;
 IF NOT FOUND OR a.estado<>'pendiente' THEN RAISE EXCEPTION 'Aporte inexistente o ya revisado'; END IF;
 IF a.autor=v_actor THEN RAISE EXCEPTION 'No se permite revisar aportes propios' USING ERRCODE='42501'; END IF;
 IF p_decision='aprobado' THEN
 IF a.fuente LIKE 'PRUEBA-H06.1%' OR a.fuente LIKE 'RLS_TEST_%' THEN RAISE EXCEPTION 'No aprobar datos de prueba'; END IF;
 IF a.campo='fuente' THEN
 PERFORM 1 FROM public.sitios WHERE id=a.sitio_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Sitio inexistente'; END IF;
 IF EXISTS(SELECT 1 FROM public.fuentes WHERE sitio_id=a.sitio_id AND referencia=a.fuente AND pagina IS NOT DISTINCT FROM a.pagina) THEN RAISE EXCEPTION 'Fuente duplicada'; END IF;
 INSERT INTO public.fuentes(sitio_id,referencia,pagina) VALUES(a.sitio_id,a.fuente,a.pagina);
 ELSIF a.campo='caracteristica' THEN
 PERFORM 1 FROM public.sitios WHERE id=a.sitio_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Sitio inexistente'; END IF;
 SELECT jsonb_build_object('estado',estado,'evidencia',evidencia) INTO v_car FROM public.sitios_caracteristicas WHERE sitio_id=a.sitio_id AND tipo=a.valor->>'tipo';
 IF coalesce(v_car,'null'::jsonb) IS DISTINCT FROM a.valor->'base' THEN RAISE EXCEPTION 'Conflicto de característica' USING ERRCODE='40001'; END IF;
 INSERT INTO public.sitios_caracteristicas(sitio_id,tipo,estado,evidencia) VALUES(a.sitio_id,a.valor->>'tipo',a.valor->>'estado',a.valor->>'evidencia') ON CONFLICT(sitio_id,tipo) DO UPDATE SET estado=excluded.estado,evidencia=excluded.evidencia;
 ELSIF a.campo='nuevo_sitio' THEN
 IF a.sitio_id IS NOT NULL OR NOT public.nuevo_sitio_valido(a.valor) THEN RAISE EXCEPTION 'Nuevo sitio inválido'; END IF;
 PERFORM pg_advisory_xact_lock(726031);
 IF EXISTS(SELECT 1 FROM public.sitios WHERE lower(trim(nombre))=lower(trim(a.valor->>'nombre')) AND departamento=a.valor->>'departamento') THEN RAISE EXCEPTION 'Posible duplicado: revisar catálogo'; END IF;
 v_site_id:='GT-N-'||gen_random_uuid()::text;
 INSERT INTO public.sitios(id,nombre,departamento,municipio) VALUES(v_site_id,trim(a.valor->>'nombre'),a.valor->>'departamento',nullif(trim(a.valor->>'municipio'),''));
 INSERT INTO public.fuentes(sitio_id,referencia,pagina) VALUES(v_site_id,a.fuente,a.pagina);
 ELSE
 IF a.campo NOT IN ('nombre','municipio','region','temporalidad','primer_reporte','hallazgos') OR NOT (a.valor ? 'base') OR jsonb_typeof(a.valor->'valor') IS DISTINCT FROM 'string' THEN RAISE EXCEPTION 'Aporte no compatible'; END IF;
 SELECT * INTO s FROM public.sitios WHERE id=a.sitio_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Sitio inexistente'; END IF;
 v_actual:=to_jsonb(s)->>a.campo;
 v_nuevo:=trim(a.valor->>'valor');
 IF v_actual IS DISTINCT FROM (a.valor->>'base') THEN RAISE EXCEPTION 'Conflicto: el valor vigente cambió' USING ERRCODE='40001'; END IF;
 IF length(v_nuevo) NOT BETWEEN 1 AND 10000 OR v_nuevo IS NOT DISTINCT FROM v_actual THEN RAISE EXCEPTION 'Valor inválido'; END IF;
 EXECUTE format('UPDATE public.sitios SET %I=$1 WHERE id=$2',a.campo) USING v_nuevo,a.sitio_id;
 END IF;
 END IF;
 UPDATE public.aportes SET estado=p_decision,revisor=v_actor,revisado_en=now(),observacion=trim(p_observacion) WHERE id=p_id;
 INSERT INTO public.auditoria(aporte_id,actor,accion,detalle) VALUES(p_id,v_actor,p_decision,jsonb_build_object('sitio_id',coalesce(v_site_id,a.sitio_id),'campo',a.campo,'base',a.valor->'base','propuesta',a.valor,'anterior',v_actual,'nuevo',v_nuevo,'observacion',trim(p_observacion),'publicacion_autorizada',false));
END $$;
REVOKE ALL ON FUNCTION public.revisar_aporte(uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.revisar_aporte(uuid,text,text) TO authenticated;
COMMIT;
