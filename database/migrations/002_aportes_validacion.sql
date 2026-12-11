BEGIN;
CREATE FUNCTION public.crear_aporte(p_sitio text,p_campo text,p_valor text,p_fuente text,p_pagina text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_id uuid; v_base text;
BEGIN
 IF auth.uid() IS NULL OR public.mi_rol() IS NULL THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_campo IS NULL OR p_campo NOT IN ('nombre','municipio','region','temporalidad','primer_reporte','hallazgos') THEN RAISE EXCEPTION 'Campo no admitido'; END IF;
 IF p_valor IS NULL OR length(trim(p_valor)) NOT BETWEEN 1 AND 10000 OR p_fuente IS NULL OR length(trim(p_fuente)) NOT BETWEEN 1 AND 2000 OR length(coalesce(p_pagina,''))>100 THEN RAISE EXCEPTION 'Longitud o contenido inválido'; END IF;
 SELECT CASE p_campo WHEN 'nombre' THEN nombre WHEN 'municipio' THEN municipio WHEN 'region' THEN region WHEN 'temporalidad' THEN temporalidad WHEN 'primer_reporte' THEN primer_reporte WHEN 'hallazgos' THEN hallazgos END INTO v_base FROM public.sitios WHERE id=p_sitio;
 IF NOT FOUND THEN RAISE EXCEPTION 'Sitio inexistente'; END IF;
 IF trim(p_valor) IS NOT DISTINCT FROM v_base THEN RAISE EXCEPTION 'La propuesta coincide con el valor vigente'; END IF;
 INSERT INTO public.aportes(sitio_id,autor,campo,valor,fuente,pagina) VALUES(p_sitio,auth.uid(),p_campo,jsonb_build_object('valor',trim(p_valor),'base',v_base),trim(p_fuente),nullif(trim(p_pagina),'')) RETURNING id INTO v_id;
 RETURN v_id;
END $$;
REVOKE ALL ON FUNCTION public.crear_aporte(text,text,text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.crear_aporte(text,text,text,text,text) TO authenticated;
REVOKE INSERT(sitio_id,campo,valor,fuente,pagina) ON public.aportes FROM authenticated;
COMMIT;
