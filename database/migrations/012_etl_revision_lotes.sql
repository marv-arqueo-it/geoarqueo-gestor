-- ETL-12: revision de propuestas ETL expresamente seleccionadas.
-- No expone tablas ETL, no publica y reutiliza la revision individual.
BEGIN;

CREATE FUNCTION public.listar_etl_revision(
    p_departamento text DEFAULT NULL,
    p_ejecucion text DEFAULT NULL,
    p_desplazamiento integer DEFAULT 0
) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $func$
DECLARE v_actor uuid:=auth.uid(); v_lotes jsonb; v_fichas jsonb:='[]'::jsonb; v_total integer:=0;
BEGIN
    IF v_actor IS NULL OR coalesce(public.mi_rol(),'') NOT IN ('administrador','revisor') THEN
        RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501';
    END IF;
    IF (p_departamento IS NULL) <> (p_ejecucion IS NULL)
       OR p_desplazamiento IS NULL OR p_desplazamiento NOT BETWEEN 0 AND 1000000 THEN
        RAISE EXCEPTION 'Filtro ETL invalido';
    END IF;

    SELECT coalesce(jsonb_agg(to_jsonb(l) ORDER BY l.departamento,l.id_ejecucion),'[]'::jsonb)
    INTO v_lotes FROM (
        SELECT p.departamento,p.id_ejecucion,count(*) AS pendientes
        FROM etl.propuestas p JOIN public.aportes a ON a.id=p.aporte_id
        WHERE a.estado='pendiente' AND a.campo='nuevo_sitio' AND a.autor<>v_actor
        GROUP BY p.departamento,p.id_ejecucion
    ) l;

    IF p_departamento IS NOT NULL THEN
        SELECT count(*) INTO v_total
        FROM etl.propuestas p JOIN public.aportes a ON a.id=p.aporte_id
        WHERE (p.departamento,p.id_ejecucion)=(p_departamento,p_ejecucion)
          AND a.estado='pendiente' AND a.campo='nuevo_sitio' AND a.autor<>v_actor;

        SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.numero_extraccion,x.aporte_id),'[]'::jsonb)
        INTO v_fichas FROM (
            SELECT a.id AS aporte_id,p.id_ficha,f.numero_extraccion,
                   a.valor->>'nombre' AS nombre,a.valor->>'departamento' AS departamento,
                   a.valor->>'municipio' AS municipio,a.fuente,a.pagina,
                   EXISTS (
                     SELECT 1 FROM etl.homonimos_confirmados h
                     WHERE (h.departamento,h.id_ejecucion)=(p.departamento,p.id_ejecucion)
                       AND p.id_ficha IN (h.id_ficha_a,h.id_ficha_b)
                   ) AS homonimo_confirmado
            FROM etl.propuestas p
            JOIN public.aportes a ON a.id=p.aporte_id
            JOIN etl.fichas f ON (f.departamento,f.id_ejecucion,f.id_ficha)=
                                   (p.departamento,p.id_ejecucion,p.id_ficha)
            WHERE (p.departamento,p.id_ejecucion)=(p_departamento,p_ejecucion)
              AND a.estado='pendiente' AND a.campo='nuevo_sitio' AND a.autor<>v_actor
            ORDER BY f.numero_extraccion,a.id
            LIMIT 100 OFFSET p_desplazamiento
        ) x;
    END IF;
    RETURN jsonb_build_object('lotes',v_lotes,'fichas',v_fichas,'total',v_total,
        'desplazamiento',p_desplazamiento,'limite',100);
END;
$func$;

CREATE FUNCTION public.revisar_lote_etl(
    p_departamento text,
    p_ejecucion text,
    p_ids uuid[],
    p_decision text,
    p_observacion text
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $func$
DECLARE v_actor uuid:=auth.uid(); v_total integer; v_bloqueadas integer; v_id uuid;
BEGIN
    IF v_actor IS NULL OR coalesce(public.mi_rol(),'') NOT IN ('administrador','revisor') THEN
        RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501';
    END IF;
    IF p_departamento IS NULL OR p_ejecucion IS NULL
       OR p_ids IS NULL OR cardinality(p_ids) NOT BETWEEN 1 AND 100
       OR array_ndims(p_ids) IS DISTINCT FROM 1
       OR p_decision IS NULL OR p_decision NOT IN ('aprobado','rechazado')
       OR p_observacion IS NULL OR length(btrim(p_observacion)) NOT BETWEEN 1 AND 2000 THEN
        RAISE EXCEPTION 'Seleccion o justificacion invalida';
    END IF;

    v_total:=cardinality(p_ids);
    IF (SELECT count(DISTINCT i) FROM unnest(p_ids) AS u(i)) <> v_total THEN
        RAISE EXCEPTION 'Seleccion repetida o nula';
    END IF;

    -- Seleccion explicita de un solo lote. Bloqueo ordenado para evitar carreras
    -- con revisiones individuales y otros lotes antes de ejecutar decisiones.
    PERFORM a.id
    FROM public.aportes a JOIN etl.propuestas p ON p.aporte_id=a.id
    WHERE a.id=ANY(p_ids) AND (p.departamento,p.id_ejecucion)=(p_departamento,p_ejecucion)
      AND a.campo='nuevo_sitio' AND a.estado='pendiente' AND a.autor<>v_actor
    ORDER BY a.id FOR UPDATE OF a;
    GET DIAGNOSTICS v_bloqueadas = ROW_COUNT;
    IF v_bloqueadas<>v_total THEN
        RAISE EXCEPTION 'La seleccion contiene aportes propios, ajenos al lote o ya revisados'
            USING ERRCODE='42501';
    END IF;

    -- Cada decision conserva todas las comprobaciones, fuentes, vinculacion
    -- privada y auditoria de la revision individual. Una falla revierte todo.
    FOR v_id IN SELECT i FROM unnest(p_ids) AS u(i) ORDER BY i LOOP
        PERFORM public.revisar_aporte(v_id,p_decision,p_observacion);
    END LOOP;
    RETURN jsonb_build_object('procesadas',v_total,'decision',p_decision,
        'departamento',p_departamento,'id_ejecucion',p_ejecucion,
        'publicacion_autorizada',false);
END;
$func$;

REVOKE ALL ON FUNCTION public.listar_etl_revision(text,text,integer)
    FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.revisar_lote_etl(text,text,uuid[],text,text)
    FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.listar_etl_revision(text,text,integer),
    public.revisar_lote_etl(text,text,uuid[],text,text) TO authenticated;

COMMENT ON FUNCTION public.listar_etl_revision(text,text,integer) IS
    'Lista minima de propuestas ETL pendientes revisables por la cuenta independiente; sin inventario privado.';
COMMENT ON FUNCTION public.revisar_lote_etl(text,text,uuid[],text,text) IS
    'Maximo 100 IDs expresamente seleccionados de un lote. Transaccion atomica; no publica.';
COMMIT;
