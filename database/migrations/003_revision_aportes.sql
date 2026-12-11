BEGIN;
CREATE FUNCTION public.revisar_aporte(p_id uuid,p_decision text,p_observacion text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE a public.aportes%ROWTYPE; s public.sitios%ROWTYPE; v_actual text; v_nuevo text; v_actor uuid:=auth.uid();
BEGIN
 IF v_actor IS NULL OR coalesce(public.mi_rol(),'') NOT IN ('revisor','administrador') THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_decision IS NULL OR p_decision NOT IN ('aprobado','rechazado') OR p_observacion IS NULL OR length(trim(p_observacion)) NOT BETWEEN 1 AND 2000 THEN RAISE EXCEPTION 'Decisión o justificación inválida'; END IF;
 SELECT * INTO a FROM public.aportes WHERE id=p_id FOR UPDATE;
 IF NOT FOUND OR a.estado<>'pendiente' THEN RAISE EXCEPTION 'Aporte inexistente o ya revisado'; END IF;
 IF a.autor=v_actor THEN RAISE EXCEPTION 'No se permite revisar aportes propios' USING ERRCODE='42501'; END IF;
 IF p_decision='aprobado' THEN
 IF a.fuente LIKE 'PRUEBA-H06.1%' OR a.fuente LIKE 'RLS_TEST_%' THEN RAISE EXCEPTION 'No aprobar datos de prueba'; END IF;
 IF a.campo NOT IN ('nombre','municipio','region','temporalidad','primer_reporte','hallazgos') OR NOT (a.valor ? 'base') OR jsonb_typeof(a.valor->'valor') IS DISTINCT FROM 'string' THEN RAISE EXCEPTION 'Aporte no compatible'; END IF;
 SELECT * INTO s FROM public.sitios WHERE id=a.sitio_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Sitio inexistente'; END IF;
 v_actual:=to_jsonb(s)->>a.campo;
 v_nuevo:=trim(a.valor->>'valor');
 IF v_actual IS DISTINCT FROM (a.valor->>'base') THEN RAISE EXCEPTION 'Conflicto: el valor vigente cambió' USING ERRCODE='40001'; END IF;
 IF length(v_nuevo) NOT BETWEEN 1 AND 10000 OR v_nuevo IS NOT DISTINCT FROM v_actual THEN RAISE EXCEPTION 'Valor inválido'; END IF;
 EXECUTE format('UPDATE public.sitios SET %I=$1 WHERE id=$2',a.campo) USING v_nuevo,a.sitio_id;
 END IF;
 UPDATE public.aportes SET estado=p_decision,revisor=v_actor,revisado_en=now(),observacion=trim(p_observacion) WHERE id=p_id;
 INSERT INTO public.auditoria(aporte_id,actor,accion,detalle) VALUES(p_id,v_actor,p_decision,jsonb_build_object('sitio_id',a.sitio_id,'campo',a.campo,'base',a.valor->'base','propuesta',a.valor->'valor','anterior',v_actual,'nuevo',v_nuevo,'observacion',trim(p_observacion),'publicacion_autorizada',false));
END $$;
REVOKE ALL ON FUNCTION public.revisar_aporte(uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.revisar_aporte(uuid,text,text) TO authenticated;
COMMIT;
