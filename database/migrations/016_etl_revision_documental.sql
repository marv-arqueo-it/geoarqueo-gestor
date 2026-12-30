-- ETL-15C: propuestas documentales privadas, revisión independiente.
BEGIN;
ALTER TABLE public.sitios
 ADD COLUMN antecedentes text, ADD COLUMN historia text, ADD COLUMN arquitectura text,
 ADD COLUMN distribucion_espacial text, ADD COLUMN bibliografia text;
ALTER TABLE public.aportes DROP CONSTRAINT aportes_campo_check;
ALTER TABLE public.aportes ADD CONSTRAINT aportes_campo_check CHECK(campo IN
 ('nuevo_sitio','nombre','departamento','municipio','region','temporalidad','primer_reporte','hallazgos','caracteristica','fuente',
 'antecedentes','historia','arquitectura','distribucion_espacial','bibliografia'));
CREATE OR REPLACE FUNCTION public.crear_aporte(p_sitio text,p_campo text,p_valor text,p_fuente text,p_pagina text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_id uuid; v_base text;
BEGIN
 IF auth.uid() IS NULL OR public.mi_rol() IS NULL THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_campo IS NULL OR p_campo NOT IN ('nombre','municipio','region','temporalidad','primer_reporte','hallazgos','antecedentes','historia','arquitectura','distribucion_espacial','bibliografia') THEN RAISE EXCEPTION 'Campo no admitido'; END IF;
 IF p_valor IS NULL OR length(trim(p_valor)) NOT BETWEEN 1 AND 10000 OR p_fuente IS NULL OR length(trim(p_fuente)) NOT BETWEEN 1 AND 2000 OR length(coalesce(p_pagina,''))>100 THEN RAISE EXCEPTION 'Longitud o contenido inválido'; END IF;
 SELECT to_jsonb(s)->>p_campo INTO v_base FROM public.sitios s WHERE id=p_sitio;
 IF NOT FOUND THEN RAISE EXCEPTION 'Sitio inexistente'; END IF;
 IF p_campo='municipio' AND NOT EXISTS(SELECT 1 FROM public.sitios WHERE id=p_sitio AND public.territorio_valido(departamento,trim(p_valor))) THEN RAISE EXCEPTION 'Municipio inválido'; END IF;
 IF trim(p_valor) IS NOT DISTINCT FROM v_base THEN RAISE EXCEPTION 'La propuesta coincide con el valor vigente'; END IF;
 INSERT INTO public.aportes(sitio_id,autor,campo,valor,fuente,pagina) VALUES(p_sitio,auth.uid(),p_campo,jsonb_build_object('valor',trim(p_valor),'base',v_base),trim(p_fuente),nullif(trim(p_pagina),'')) RETURNING id INTO v_id;
 RETURN v_id;
END $$;

CREATE OR REPLACE FUNCTION public.revisar_aporte(p_id uuid,p_decision text,p_observacion text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE a public.aportes%ROWTYPE; s public.sitios%ROWTYPE; v_site_id text; v_car jsonb; v_actual text; v_nuevo text; v_actor uuid:=auth.uid();
 v_etl etl.propuestas%ROWTYPE; v_es_etl boolean;
BEGIN
 IF v_actor IS NULL OR coalesce(public.mi_rol(),'') NOT IN ('revisor','administrador') THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_decision IS NULL OR p_decision NOT IN ('aprobado','rechazado') OR p_observacion IS NULL OR length(trim(p_observacion)) NOT BETWEEN 1 AND 2000 THEN RAISE EXCEPTION 'Decisión o justificación inválida'; END IF;
 SELECT * INTO a FROM public.aportes WHERE id=p_id FOR UPDATE;
 IF NOT FOUND OR a.estado<>'pendiente' THEN RAISE EXCEPTION 'Aporte inexistente o ya revisado'; END IF;
 IF a.autor=v_actor THEN RAISE EXCEPTION 'No se permite revisar aportes propios' USING ERRCODE='42501'; END IF;
 IF p_decision='aprobado' THEN
 IF a.fuente LIKE 'PRUEBA-H06.1%' OR a.fuente LIKE 'RLS_TEST_%' THEN RAISE EXCEPTION 'No aprobar datos de prueba'; END IF;
 IF a.campo='departamento' THEN
 SELECT * INTO s FROM public.sitios WHERE id=a.sitio_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Sitio inexistente'; END IF;
 IF jsonb_build_object('departamento',s.departamento,'municipio',s.municipio) IS DISTINCT FROM a.valor->'base' THEN RAISE EXCEPTION 'Conflicto territorial' USING ERRCODE='40001'; END IF;
 IF NOT public.territorio_valido(a.valor->>'departamento',a.valor->>'municipio') THEN RAISE EXCEPTION 'Territorio inválido'; END IF;
 UPDATE public.sitios SET departamento=a.valor->>'departamento',municipio=a.valor->>'municipio' WHERE id=a.sitio_id;
 ELSIF a.campo='fuente' THEN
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
 IF a.sitio_id IS NOT NULL OR NOT public.territorio_valido(a.valor->>'departamento',a.valor->>'municipio') OR NOT public.nuevo_sitio_valido(a.valor) THEN RAISE EXCEPTION 'Nuevo sitio inválido'; END IF;
 PERFORM pg_advisory_xact_lock(726031);
 -- Solamente un aporte trazado por ETL puede utilizar una excepcion
 -- privada, explicita y por par; los aportes manuales no cambian.
 SELECT * INTO v_etl FROM etl.propuestas p WHERE p.aporte_id=a.id FOR UPDATE;
 v_es_etl:=FOUND;
 IF v_es_etl AND (
     v_etl.sitio_operativo IS NOT NULL OR v_etl.autor<>a.autor
     OR NOT EXISTS (
         SELECT 1 FROM etl.fichas f
         WHERE (f.departamento,f.id_ejecucion,f.id_ficha)=
               (v_etl.departamento,v_etl.id_ejecucion,v_etl.id_ficha)
           AND f.departamento=a.valor->>'departamento'
           AND btrim(f.nombre)=a.valor->>'nombre'
           AND a.valor->'municipio'='null'::jsonb
     )
 ) THEN RAISE EXCEPTION 'Trazabilidad ETL incompatible'; END IF;
 IF EXISTS(
     SELECT 1 FROM public.sitios vigente
     WHERE lower(trim(vigente.nombre))=lower(trim(a.valor->>'nombre'))
       AND vigente.departamento=a.valor->>'departamento'
       AND NOT (
           v_es_etl AND EXISTS (
               SELECT 1 FROM etl.propuestas otra
               JOIN etl.homonimos_confirmados h ON
                   (h.departamento,h.id_ejecucion)=(otra.departamento,otra.id_ejecucion)
                 AND h.id_ficha_a=least(otra.id_ficha,v_etl.id_ficha)
                 AND h.id_ficha_b=greatest(otra.id_ficha,v_etl.id_ficha)
               WHERE otra.sitio_operativo=vigente.id
                 AND (otra.departamento,otra.id_ejecucion)=
                     (v_etl.departamento,v_etl.id_ejecucion)
           )
       )
 ) THEN RAISE EXCEPTION 'Posible duplicado: revisar catálogo'; END IF;
 v_site_id:='GT-N-'||gen_random_uuid()::text;
 INSERT INTO public.sitios(id,nombre,departamento,municipio) VALUES(v_site_id,trim(a.valor->>'nombre'),a.valor->>'departamento',nullif(trim(a.valor->>'municipio'),''));
 INSERT INTO public.fuentes(sitio_id,referencia,pagina) VALUES(v_site_id,a.fuente,a.pagina);
 IF v_es_etl THEN
     UPDATE etl.propuestas SET sitio_operativo=v_site_id WHERE aporte_id=a.id;
 END IF;
 ELSE
 IF a.campo NOT IN ('nombre','municipio','region','temporalidad','primer_reporte','hallazgos','antecedentes','historia','arquitectura','distribucion_espacial','bibliografia') OR NOT (a.valor ? 'base') OR jsonb_typeof(a.valor->'valor') IS DISTINCT FROM 'string' THEN RAISE EXCEPTION 'Aporte no compatible'; END IF;
 SELECT * INTO s FROM public.sitios WHERE id=a.sitio_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Sitio inexistente'; END IF;
 v_actual:=to_jsonb(s)->>a.campo;
 v_nuevo:=trim(a.valor->>'valor');
 IF v_actual IS DISTINCT FROM (a.valor->>'base') THEN RAISE EXCEPTION 'Conflicto: el valor vigente cambió' USING ERRCODE='40001'; END IF;
 IF length(v_nuevo) NOT BETWEEN 1 AND 10000 OR v_nuevo IS NOT DISTINCT FROM v_actual THEN RAISE EXCEPTION 'Valor inválido'; END IF;
 IF a.campo='municipio' AND NOT public.territorio_valido(s.departamento,v_nuevo) THEN RAISE EXCEPTION 'Municipio no pertenece al departamento'; END IF;
 EXECUTE format('UPDATE public.sitios SET %I=$1 WHERE id=$2',a.campo) USING v_nuevo,a.sitio_id;
 END IF;
 END IF;
 UPDATE public.aportes SET estado=p_decision,revisor=v_actor,revisado_en=now(),observacion=trim(p_observacion) WHERE id=p_id;
 INSERT INTO public.auditoria(aporte_id,actor,accion,detalle) VALUES(p_id,v_actor,p_decision,jsonb_build_object('sitio_id',coalesce(v_site_id,a.sitio_id),'campo',a.campo,'base',a.valor->'base','propuesta',a.valor,'anterior',v_actual,'nuevo',v_nuevo,'observacion',trim(p_observacion),'publicacion_autorizada',false));
END $$;

CREATE OR REPLACE VIEW etl.candidatos_documentales AS
WITH base AS (
    SELECT p.departamento,p.id_ejecucion,p.id_ficha,f.numero_extraccion,
           s.id AS sitio_id,s.nombre,a.fuente,a.pagina,
           f.pagina_inicio,f.pagina_fin,
           k.campo,k.destino,
           f.datos->'campos'->k.campo AS dato,
           to_jsonb(s)->>k.campo AS valor_actual
    FROM etl.propuestas p
    JOIN etl.fichas f USING(departamento,id_ejecucion,id_ficha)
    JOIN public.aportes a ON a.id=p.aporte_id
    JOIN public.sitios s ON s.id=p.sitio_operativo AND s.departamento=p.departamento
    CROSS JOIN (VALUES
      ('region','sitios'),('temporalidad','sitios'),('primer_reporte','sitios'),
      ('hallazgos','sitios'),('antecedentes','documentacion'),
      ('historia','documentacion'),('arquitectura','documentacion'),
      ('distribucion_espacial','documentacion'),('bibliografia','documentacion')
    ) k(campo,destino)
    WHERE a.estado='aprobado' AND a.campo='nuevo_sitio'
), datos AS (
    SELECT base.*,
           jsonb_typeof(dato->'original') AS tipo_original,
           CASE WHEN jsonb_typeof(dato->'original')='string' THEN dato->>'original' END AS texto_original,
           CASE WHEN jsonb_typeof(dato->'candidatos')='array'
                THEN jsonb_array_length(dato->'candidatos') END AS total_candidatos
    FROM base
), normalizados AS (
    SELECT datos.*,
           btrim(regexp_replace(texto_original,'[[:space:]]+',' ','g')) AS texto_normalizado
    FROM datos
)
SELECT departamento,id_ejecucion,id_ficha,numero_extraccion,sitio_id,nombre,
       fuente,pagina,pagina_inicio,pagina_fin,campo,destino,tipo_original,
       total_candidatos,texto_original,texto_normalizado,valor_actual,
       CASE
         WHEN nullif(btrim(valor_actual),'') IS NOT NULL THEN 'valor_vigente'
         WHEN total_candidatos IS DISTINCT FROM 1
           OR tipo_original IS DISTINCT FROM 'string'
           OR dato->'original' IS DISTINCT FROM dato->'candidatos'->0
           THEN 'requiere_contraste'
         WHEN texto_normalizado IS NULL OR texto_normalizado='' THEN 'sin_texto'
         WHEN lower(texto_normalizado) IN ('x','no','0','n/d','n/a','sin información',
             'sin informacion','no cuenta con esta información','no cuenta con esta informacion',
             'no determinado','desconocido','-') THEN 'marcador_documental'
         WHEN length(btrim(texto_original))>10000 THEN 'requiere_edicion'
         ELSE 'pendiente_revision'
       END AS estado_preparacion,
       false AS publicacion_autorizada
FROM normalizados;


COMMENT ON VIEW etl.candidatos_documentales IS 'Candidatos privados. Todos los campos operativos requieren revisión independiente.';
CREATE TABLE etl.propuestas_documentales (
    departamento text NOT NULL,
    id_ejecucion text NOT NULL,
    id_ficha text NOT NULL,
    campo text NOT NULL CHECK(campo IN ('region','temporalidad','primer_reporte','hallazgos',
        'antecedentes','historia','arquitectura','distribucion_espacial','bibliografia',
        'monumentos','juego_pelota','edificios','arte_rupestre','plazas')),
    aporte_id uuid NOT NULL UNIQUE REFERENCES public.aportes(id) ON DELETE RESTRICT,
    registrado_en timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY(departamento,id_ejecucion,id_ficha,campo),
    FOREIGN KEY(departamento,id_ejecucion,id_ficha) REFERENCES etl.propuestas(departamento,id_ejecucion,id_ficha)
);
ALTER TABLE etl.propuestas_documentales ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON etl.propuestas_documentales FROM PUBLIC,anon,authenticated,service_role;

CREATE VIEW etl.enriquecimiento_revisable AS
SELECT d.departamento,d.id_ejecucion,d.id_ficha,d.numero_extraccion,d.sitio_id,d.nombre,
       d.campo,jsonb_build_array(d.id_ficha,d.campo)::text AS clave,d.campo AS campo_aporte,
       d.fuente,d.pagina,d.pagina_inicio,d.pagina_fin,
       jsonb_build_object('valor',btrim(d.texto_original)) AS propuesta,
       d.texto_original AS evidencia, NULL::text AS contraste,
       d.estado_preparacion
FROM etl.candidatos_documentales d
WHERE d.estado_preparacion='pendiente_revision' AND length(btrim(d.texto_original)) BETWEEN 1 AND 10000
UNION ALL
SELECT c.departamento,c.id_ejecucion,c.id_ficha,c.numero_extraccion,c.sitio_id,c.nombre,
       c.tipo,jsonb_build_array(c.id_ficha,c.tipo)::text,'caracteristica',
       c.fuente,c.pagina,c.pagina_inicio,c.pagina_fin,
       jsonb_build_object('tipo',c.tipo,'estado',c.estado_provisional,
           'evidencia',btrim(c.evidencia_privada->>'texto_candidato')),
       c.evidencia_privada->>'texto_original',c.evidencia_privada->>'tabla_original',
       c.estado_preparacion
FROM etl.candidatos_caracteristicas_documentales c
WHERE c.estado_preparacion='pendiente_revision'
  AND c.estado_provisional IN ('documentado','no_identificado','sin_informacion','destruccion_reportada')
  AND length(btrim(c.evidencia_privada->>'texto_candidato')) BETWEEN 1 AND 10000;
REVOKE ALL ON etl.enriquecimiento_revisable FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.listar_etl_documentacion(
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
   SELECT departamento,id_ejecucion,count(*) pendientes FROM filas GROUP BY departamento,id_ejecucion
 ), filtro AS (
   SELECT * FROM filas WHERE (departamento,id_ejecucion)=(p_departamento,p_ejecucion)
 ), pagina AS (
   SELECT * FROM filtro ORDER BY numero_extraccion,campo,id_ficha LIMIT 20 OFFSET p_desplazamiento
 )
 SELECT jsonb_build_object(
   'lotes',(SELECT coalesce(jsonb_agg(to_jsonb(l) ORDER BY l.departamento,l.id_ejecucion),'[]'::jsonb) FROM lotes l),
   'fichas',(SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY p.numero_extraccion,p.campo,p.id_ficha),'[]'::jsonb) FROM pagina p),
   'total',(SELECT count(*) FROM filtro),'limite',20) INTO v_resultado;
 RETURN v_resultado;
END $$;

CREATE FUNCTION public.proponer_lote_documental(p_departamento text,p_ejecucion text,p_claves text[])
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_actor uuid:=auth.uid(); v_clave text; c record; v_aporte uuid; n integer:=0;
BEGIN
 IF v_actor IS NULL OR coalesce(public.mi_rol(),'')<>'administrador' THEN
   RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_departamento IS NULL OR p_ejecucion IS NULL OR p_claves IS NULL
    OR cardinality(p_claves) NOT BETWEEN 1 AND 20 OR array_ndims(p_claves) IS DISTINCT FROM 1
    OR (SELECT count(DISTINCT x) FROM unnest(p_claves) u(x))<>cardinality(p_claves) THEN
   RAISE EXCEPTION 'Seleccion documental invalida'; END IF;
 PERFORM 1 FROM etl.ejecuciones e WHERE (e.departamento,e.id_ejecucion)=(p_departamento,p_ejecucion)
   FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Lote inexistente'; END IF;
 FOR v_clave IN SELECT x FROM unnest(p_claves) u(x) ORDER BY x LOOP
   SELECT * INTO c FROM etl.enriquecimiento_revisable v
   WHERE (v.departamento,v.id_ejecucion,v.clave)=(p_departamento,p_ejecucion,v_clave);
   IF NOT FOUND THEN RAISE EXCEPTION 'Candidato no elegible'; END IF;
   PERFORM 1 FROM public.sitios s WHERE s.id=c.sitio_id FOR UPDATE;
   SELECT * INTO c FROM etl.enriquecimiento_revisable v
   WHERE (v.departamento,v.id_ejecucion,v.clave)=(p_departamento,p_ejecucion,v_clave);
   IF NOT FOUND OR EXISTS(SELECT 1 FROM etl.propuestas_documentales t
      WHERE (t.departamento,t.id_ejecucion,t.id_ficha,t.campo)=(p_departamento,p_ejecucion,c.id_ficha,c.campo))
      OR EXISTS(SELECT 1 FROM public.aportes a WHERE a.sitio_id=c.sitio_id
        AND a.estado='pendiente' AND a.campo=c.campo_aporte
        AND (a.campo<>'caracteristica' OR a.valor->>'tipo'=c.campo)) THEN
      RAISE EXCEPTION 'Candidato no elegible o ya propuesto'; END IF;
   IF c.campo_aporte='caracteristica' THEN
     v_aporte:=public.proponer_documentacion(c.sitio_id,'caracteristica',c.campo,
        c.propuesta->>'estado',c.propuesta->>'evidencia',c.fuente,c.pagina);
   ELSE
     v_aporte:=public.crear_aporte(c.sitio_id,c.campo,c.propuesta->>'valor',c.fuente,c.pagina);
   END IF;
   INSERT INTO etl.propuestas_documentales(departamento,id_ejecucion,id_ficha,campo,aporte_id)
     VALUES(p_departamento,p_ejecucion,c.id_ficha,c.campo,v_aporte);
   n:=n+1;
 END LOOP;
 RETURN jsonb_build_object('procesadas',n,'decision','pendiente','publicacion_autorizada',false);
END $$;

CREATE FUNCTION public.revisar_lote_documental(
 p_departamento text,p_ejecucion text,p_ids uuid[],p_decision text,p_observacion text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_actor uuid:=auth.uid(); v_id uuid; n integer;
BEGIN
 IF v_actor IS NULL OR coalesce(public.mi_rol(),'') NOT IN ('administrador','revisor') THEN
   RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_departamento IS NULL OR p_ejecucion IS NULL OR p_ids IS NULL
    OR cardinality(p_ids) NOT BETWEEN 1 AND 20 OR array_ndims(p_ids) IS DISTINCT FROM 1
    OR (SELECT count(DISTINCT x) FROM unnest(p_ids) u(x))<>cardinality(p_ids)
    OR p_decision IS NULL OR p_decision NOT IN ('aprobado','rechazado')
    OR p_observacion IS NULL OR length(btrim(p_observacion)) NOT BETWEEN 1 AND 2000 THEN
   RAISE EXCEPTION 'Seleccion o justificacion invalida'; END IF;
 PERFORM a.id FROM etl.propuestas_documentales t JOIN public.aportes a ON a.id=t.aporte_id
 WHERE (t.departamento,t.id_ejecucion)=(p_departamento,p_ejecucion)
   AND a.id=ANY(p_ids) AND a.estado='pendiente' AND a.autor<>v_actor ORDER BY a.id FOR UPDATE OF a;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF n<>cardinality(p_ids) THEN
   RAISE EXCEPTION 'Seleccion propia, ajena al lote o no pendiente' USING ERRCODE='42501'; END IF;
 FOR v_id IN SELECT x FROM unnest(p_ids) u(x) ORDER BY x LOOP
   IF p_decision='aprobado' AND NOT EXISTS (
      SELECT 1 FROM etl.propuestas_documentales t
      JOIN etl.enriquecimiento_revisable c USING(departamento,id_ejecucion,id_ficha,campo)
      JOIN public.aportes a ON a.id=t.aporte_id
      WHERE a.id=v_id AND a.sitio_id=c.sitio_id AND a.campo=c.campo_aporte
        AND (a.valor-'base')=c.propuesta
   ) THEN RAISE EXCEPTION 'Candidato o estado vigente cambio'; END IF;
   PERFORM public.revisar_aporte(v_id,p_decision,p_observacion);
 END LOOP;
 RETURN jsonb_build_object('procesadas',n,'decision',p_decision,'publicacion_autorizada',false);
END $$;

REVOKE ALL ON FUNCTION public.listar_etl_documentacion(text,text,text,integer),
 public.proponer_lote_documental(text,text,text[]),
 public.revisar_lote_documental(text,text,uuid[],text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.listar_etl_documentacion(text,text,text,integer),
 public.proponer_lote_documental(text,text,text[]),
 public.revisar_lote_documental(text,text,uuid[],text,text) TO authenticated;

COMMIT;
