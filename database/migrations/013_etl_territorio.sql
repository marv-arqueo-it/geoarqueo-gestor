-- ETL-13: propuestas territoriales concordantes, con revisión independiente.
-- No altera el paquete recibido ni autoriza publicaciones.
BEGIN;

CREATE TABLE etl.propuestas_territoriales (
    departamento text NOT NULL,
    id_ejecucion text NOT NULL,
    id_ficha text NOT NULL,
    aporte_id uuid NOT NULL UNIQUE REFERENCES public.aportes(id) ON DELETE RESTRICT,
    registrado_en timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (departamento,id_ejecucion,id_ficha),
    FOREIGN KEY (departamento,id_ejecucion,id_ficha)
        REFERENCES etl.propuestas(departamento,id_ejecucion,id_ficha)
);
ALTER TABLE etl.propuestas_territoriales ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON etl.propuestas_territoriales FROM PUBLIC,anon,authenticated,service_role;

-- Solo las concordancias de dos evidencias documentales, válidas en catálogo.
CREATE VIEW etl.candidatos_territoriales AS
SELECT p.departamento,p.id_ejecucion,p.id_ficha,f.numero_extraccion,
       s.id AS sitio_id,s.nombre,s.municipio AS municipio_actual,
       m.nombre AS municipio,a.fuente,a.pagina,
       f.datos #>> '{territorio_historico,desde_ficha,original}' AS desde_ficha,
       f.datos #>> '{territorio_historico,desde_indice,original}' AS desde_indice
FROM etl.propuestas p
JOIN etl.fichas f USING (departamento,id_ejecucion,id_ficha)
JOIN public.aportes a ON a.id=p.aporte_id
JOIN public.sitios s ON s.id=p.sitio_operativo AND s.departamento=p.departamento
JOIN public.cat_departamentos d ON d.nombre=p.departamento
JOIN public.cat_municipios m ON m.departamento=d.codigo
    AND m.nombre=f.datos->>'municipio_propuesto'
WHERE a.estado='aprobado' AND a.campo='nuevo_sitio'
  AND f.datos #>> '{territorio_historico,estado}'='concordancia'
  AND f.datos #>> '{territorio_historico,desde_ficha,candidato,nombre}'=m.nombre
  AND f.datos #>> '{territorio_historico,desde_indice,candidato,nombre}'=m.nombre
  AND f.datos #>> '{territorio_historico,candidato_concordante,nombre}'=m.nombre
  AND nullif(btrim(f.datos #>> '{territorio_historico,desde_ficha,original}'),'') IS NOT NULL
  AND nullif(btrim(f.datos #>> '{territorio_historico,desde_indice,original}'),'') IS NOT NULL;
REVOKE ALL ON etl.candidatos_territoriales FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.listar_etl_territorio(
    p_modo text,
    p_departamento text DEFAULT NULL,
    p_ejecucion text DEFAULT NULL,
    p_desplazamiento integer DEFAULT 0
) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $func$
DECLARE
    v_actor uuid:=auth.uid();
    v_rol text:=coalesce(public.mi_rol(),'');
    v_lotes jsonb; v_fichas jsonb; v_total integer;
BEGIN
    IF v_actor IS NULL OR v_rol NOT IN ('administrador','revisor')
       OR (p_modo='proponer' AND v_rol<>'administrador') THEN
        RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501';
    END IF;
    IF p_modo IS NULL OR p_modo NOT IN ('proponer','revisar')
       OR (p_departamento IS NULL)<>(p_ejecucion IS NULL)
       OR p_desplazamiento IS NULL OR p_desplazamiento NOT BETWEEN 0 AND 1000000 THEN
        RAISE EXCEPTION 'Filtro territorial inválido';
    END IF;
    WITH filas AS (
        SELECT c.departamento,c.id_ejecucion,c.id_ficha,c.numero_extraccion,c.nombre,
               c.municipio,c.municipio_actual,c.desde_ficha,c.desde_indice,c.fuente,c.pagina,
               t.aporte_id
        FROM etl.candidatos_territoriales c
        LEFT JOIN etl.propuestas_territoriales t USING(departamento,id_ejecucion,id_ficha)
        LEFT JOIN public.aportes a ON a.id=t.aporte_id
        WHERE (p_modo='proponer' AND c.municipio_actual IS NULL AND t.aporte_id IS NULL
               AND NOT EXISTS (SELECT 1 FROM public.aportes ap
                    WHERE ap.sitio_id=c.sitio_id AND ap.estado='pendiente'
                      AND ap.campo IN ('departamento','municipio')))
           OR (p_modo='revisar' AND a.estado='pendiente' AND a.campo='departamento'
               AND a.autor<>v_actor AND a.sitio_id=c.sitio_id
               AND a.valor->>'municipio'=c.municipio
               AND a.valor->>'departamento'=c.departamento)
    ), lotes AS (
        SELECT departamento,id_ejecucion,count(*) AS pendientes
        FROM filas GROUP BY departamento,id_ejecucion
    ), filtro AS (
        SELECT * FROM filas WHERE (departamento,id_ejecucion)=(p_departamento,p_ejecucion)
    ), pagina AS (
        SELECT * FROM filtro ORDER BY numero_extraccion,id_ficha LIMIT 100 OFFSET p_desplazamiento
    )
    SELECT
        (SELECT coalesce(jsonb_agg(to_jsonb(l) ORDER BY l.departamento,l.id_ejecucion),'[]'::jsonb) FROM lotes l),
        (SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.numero_extraccion,x.id_ficha),'[]'::jsonb) FROM pagina x),
        (SELECT count(*) FROM filtro)
    INTO v_lotes,v_fichas,v_total;
    RETURN jsonb_build_object('lotes',v_lotes,'fichas',v_fichas,'total',v_total,'limite',100);
END;
$func$;

CREATE FUNCTION public.proponer_lote_territorial(
    p_departamento text,p_ejecucion text,p_ids text[]
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $func$
DECLARE v_actor uuid:=auth.uid(); v_c record; v_id text; v_aporte uuid; v_total integer;
BEGIN
    IF v_actor IS NULL OR coalesce(public.mi_rol(),'')<>'administrador' THEN
        RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501';
    END IF;
    IF p_departamento IS NULL OR p_ejecucion IS NULL
       OR p_ids IS NULL OR cardinality(p_ids) NOT BETWEEN 1 AND 100
       OR array_ndims(p_ids) IS DISTINCT FROM 1
       OR (SELECT count(DISTINCT x) FROM unnest(p_ids) u(x))<>cardinality(p_ids) THEN
        RAISE EXCEPTION 'Selección territorial inválida';
    END IF;
    -- Bloqueo de los sitios y del puente ETL antes de contrastar el estado.
    PERFORM p.id_ficha
    FROM etl.propuestas p JOIN public.sitios s ON s.id=p.sitio_operativo
    WHERE (p.departamento,p.id_ejecucion)=(p_departamento,p_ejecucion)
      AND p.id_ficha=ANY(p_ids)
    ORDER BY p.id_ficha FOR UPDATE OF p,s;
    GET DIAGNOSTICS v_total=ROW_COUNT;
    IF v_total<>cardinality(p_ids) THEN RAISE EXCEPTION 'Selección fuera del lote'; END IF;
    FOR v_id IN SELECT x FROM unnest(p_ids) u(x) ORDER BY x LOOP
        SELECT * INTO v_c FROM etl.candidatos_territoriales c
        WHERE (c.departamento,c.id_ejecucion,c.id_ficha)=(p_departamento,p_ejecucion,v_id)
          AND c.municipio_actual IS NULL;
        IF NOT FOUND OR EXISTS (
            SELECT 1 FROM etl.propuestas_territoriales t
            WHERE (t.departamento,t.id_ejecucion,t.id_ficha)=(p_departamento,p_ejecucion,v_id)
        ) OR EXISTS (
            SELECT 1 FROM public.aportes a WHERE a.sitio_id=v_c.sitio_id
              AND a.estado='pendiente' AND a.campo IN ('departamento','municipio')
        ) THEN RAISE EXCEPTION 'Ficha sin concordancia elegible o ya propuesta: %',v_id; END IF;
        v_aporte:=public.proponer_territorio(v_c.sitio_id,v_c.departamento,v_c.municipio,v_c.fuente,v_c.pagina);
        INSERT INTO etl.propuestas_territoriales(departamento,id_ejecucion,id_ficha,aporte_id)
        VALUES(p_departamento,p_ejecucion,v_id,v_aporte);
    END LOOP;
    RETURN jsonb_build_object('procesadas',v_total,'decision','pendiente','publicacion_autorizada',false);
END;
$func$;

CREATE FUNCTION public.revisar_lote_territorial(
    p_departamento text,p_ejecucion text,p_ids uuid[],p_decision text,p_observacion text
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $func$
DECLARE v_actor uuid:=auth.uid(); v_id uuid; v_total integer;
BEGIN
    IF v_actor IS NULL OR coalesce(public.mi_rol(),'') NOT IN ('administrador','revisor') THEN
        RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501';
    END IF;
    IF p_departamento IS NULL OR p_ejecucion IS NULL
       OR p_ids IS NULL OR cardinality(p_ids) NOT BETWEEN 1 AND 100
       OR array_ndims(p_ids) IS DISTINCT FROM 1
       OR (SELECT count(DISTINCT x) FROM unnest(p_ids) u(x))<>cardinality(p_ids)
       OR p_decision IS NULL OR p_decision NOT IN ('aprobado','rechazado')
       OR p_observacion IS NULL OR length(btrim(p_observacion)) NOT BETWEEN 1 AND 2000 THEN
        RAISE EXCEPTION 'Selección o justificación inválida';
    END IF;
    PERFORM a.id
    FROM etl.propuestas_territoriales t JOIN public.aportes a ON a.id=t.aporte_id
    WHERE (t.departamento,t.id_ejecucion)=(p_departamento,p_ejecucion)
      AND a.id=ANY(p_ids) AND a.estado='pendiente' AND a.campo='departamento' AND a.autor<>v_actor
    ORDER BY a.id FOR UPDATE OF a;
    GET DIAGNOSTICS v_total=ROW_COUNT;
    IF v_total<>cardinality(p_ids) THEN
        RAISE EXCEPTION 'Selección fuera del lote, propia o no pendiente' USING ERRCODE='42501';
    END IF;
    FOR v_id IN SELECT x FROM unnest(p_ids) u(x) ORDER BY x LOOP
        IF p_decision='aprobado' AND NOT EXISTS (
            SELECT 1 FROM etl.propuestas_territoriales t
            JOIN etl.candidatos_territoriales c USING(departamento,id_ejecucion,id_ficha)
            JOIN public.aportes a ON a.id=t.aporte_id
            WHERE a.id=v_id AND a.sitio_id=c.sitio_id
              AND c.municipio_actual IS NULL
              AND a.valor->>'municipio'=c.municipio
              AND a.valor->>'departamento'=c.departamento
        ) THEN RAISE EXCEPTION 'La concordancia o el territorio vigente cambió'; END IF;
        PERFORM public.revisar_aporte(v_id,p_decision,p_observacion);
    END LOOP;
    RETURN jsonb_build_object('procesadas',v_total,'decision',p_decision,'publicacion_autorizada',false);
END;
$func$;

REVOKE ALL ON FUNCTION public.listar_etl_territorio(text,text,text,integer),
    public.proponer_lote_territorial(text,text,text[]),
    public.revisar_lote_territorial(text,text,uuid[],text,text)
    FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.listar_etl_territorio(text,text,text,integer),
    public.proponer_lote_territorial(text,text,text[]),
    public.revisar_lote_territorial(text,text,uuid[],text,text) TO authenticated;
COMMENT ON TABLE etl.propuestas_territoriales IS 'Puente privado; el original ETL no cambia. Revisión y auditoría en public.aportes.';
COMMIT;
