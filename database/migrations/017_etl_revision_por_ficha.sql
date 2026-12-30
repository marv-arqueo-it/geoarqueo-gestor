-- ETL-15D: agrupacion de candidatos documentales por ficha. Solo lectura; conserva RPC de 016.
BEGIN;

CREATE FUNCTION public.listar_etl_documentacion_ficha(
 p_modo text,p_departamento text DEFAULT NULL,p_ejecucion text DEFAULT NULL,
 p_desplazamiento integer DEFAULT 0
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE v_actor uuid:=auth.uid(); v_rol text:=coalesce(public.mi_rol(),''); v_resultado jsonb;
BEGIN
 IF v_actor IS NULL OR v_rol NOT IN ('administrador','revisor')
    OR (p_modo='proponer' AND v_rol<>'administrador') THEN
   RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_modo IS NULL OR p_modo NOT IN ('proponer','revisar')
    OR (p_departamento IS NULL)<>(p_ejecucion IS NULL)
    OR p_desplazamiento IS NULL OR p_desplazamiento NOT BETWEEN 0 AND 1000000 THEN
   RAISE EXCEPTION 'Filtro invalido'; END IF;
 WITH filas AS (
   SELECT c.departamento,c.id_ejecucion,c.id_ficha,c.numero_extraccion,c.sitio_id,c.nombre,
          c.campo,c.clave,c.fuente,c.pagina,c.pagina_inicio,c.pagina_fin,
          c.propuesta,c.evidencia,c.contraste,t.aporte_id
   FROM etl.enriquecimiento_revisable c
   LEFT JOIN etl.propuestas_documentales t USING(departamento,id_ejecucion,id_ficha,campo)
   LEFT JOIN public.aportes a ON a.id=t.aporte_id
   WHERE (p_modo='proponer' AND t.aporte_id IS NULL AND NOT EXISTS (
      SELECT 1 FROM public.aportes x WHERE x.sitio_id=c.sitio_id AND x.estado='pendiente'
      AND x.campo=c.campo_aporte AND (x.campo<>'caracteristica' OR x.valor->>'tipo'=c.campo)))
      OR (p_modo='revisar' AND a.estado='pendiente' AND a.autor<>v_actor
        AND a.sitio_id=c.sitio_id AND a.campo=c.campo_aporte
        AND (a.valor-'base')=c.propuesta)
 ), lotes AS (
   SELECT departamento,id_ejecucion,count(*) pendientes,
          count(DISTINCT id_ficha) fichas_pendientes
   FROM filas GROUP BY departamento,id_ejecucion
 ), filtro AS (
   SELECT * FROM filas WHERE (departamento,id_ejecucion)=(p_departamento,p_ejecucion)
 ), sitios AS (
   SELECT id_ficha,numero_extraccion,sitio_id,nombre,fuente,pagina,pagina_inicio,pagina_fin,
          count(*) campos
   FROM filtro GROUP BY id_ficha,numero_extraccion,sitio_id,nombre,fuente,pagina,pagina_inicio,pagina_fin
 ), pagina AS (
   SELECT * FROM sitios ORDER BY numero_extraccion,id_ficha LIMIT 1 OFFSET p_desplazamiento
 ), campos AS (
   SELECT f.* FROM filtro f JOIN pagina p USING(id_ficha,sitio_id)
 ), excluidos AS (
   SELECT d.campo,d.estado_preparacion FROM etl.candidatos_documentales d
   JOIN pagina p USING(id_ficha,sitio_id)
   WHERE (d.departamento,d.id_ejecucion)=(p_departamento,p_ejecucion)
     AND d.estado_preparacion IN ('requiere_contraste','sin_texto','marcador_documental','requiere_edicion')
   UNION ALL
   SELECT c.tipo,c.estado_preparacion FROM etl.candidatos_caracteristicas_documentales c
   JOIN pagina p USING(id_ficha,sitio_id)
   WHERE (c.departamento,c.id_ejecucion)=(p_departamento,p_ejecucion)
     AND c.estado_preparacion='requiere_contraste'
 )
 SELECT jsonb_build_object(
   'lotes',(SELECT coalesce(jsonb_agg(to_jsonb(l) ORDER BY l.departamento,l.id_ejecucion),'[]'::jsonb) FROM lotes l),
   'ficha',(SELECT to_jsonb(p) FROM pagina p),
   'fichas',(SELECT coalesce(jsonb_agg(to_jsonb(c) ORDER BY c.campo),'[]'::jsonb) FROM campos c),
   'excluidos',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.campo),'[]'::jsonb) FROM excluidos x),
   'total',(SELECT count(*) FROM sitios),
   'total_campos',(SELECT count(*) FROM filtro),'limite',1) INTO v_resultado;
 RETURN v_resultado;
END $$;
REVOKE ALL ON FUNCTION public.listar_etl_documentacion_ficha(text,text,text,integer)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.listar_etl_documentacion_ficha(text,text,text,integer) TO authenticated;
COMMENT ON FUNCTION public.listar_etl_documentacion_ficha(text,text,text,integer) IS
 'Bandeja privada de una ficha completa; mismas reglas de elegibilidad de 016. No modifica ni autoriza datos.';
COMMIT;
