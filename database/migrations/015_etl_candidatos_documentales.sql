-- ETL-15B: inventario privado de candidatos; no incorpora ni publica.
BEGIN;

CREATE VIEW etl.candidatos_documentales AS
WITH base AS (
    SELECT p.departamento,p.id_ejecucion,p.id_ficha,f.numero_extraccion,
           s.id AS sitio_id,s.nombre,a.fuente,a.pagina,
           f.pagina_inicio,f.pagina_fin,
           k.campo,k.destino,
           f.datos->'campos'->k.campo AS dato,
           CASE WHEN k.destino='sitios' THEN to_jsonb(s)->>k.campo END AS valor_actual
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
         WHEN length(texto_normalizado)>10000 THEN 'requiere_edicion'
         ELSE 'pendiente_revision'
       END AS estado_preparacion,
       false AS publicacion_autorizada
FROM normalizados;

CREATE VIEW etl.candidatos_caracteristicas_documentales AS
SELECT p.departamento,p.id_ejecucion,p.id_ficha,f.numero_extraccion,
       s.id AS sitio_id,s.nombre,a.fuente,a.pagina,f.pagina_inicio,f.pagina_fin,
       c.tipo,c.estado_provisional,c.estado_validado_historico,
       c.datos AS evidencia_privada,
       sc.estado AS estado_operativo,
       CASE
         WHEN sc.sitio_id IS NOT NULL THEN 'valor_vigente'
         WHEN c.estado_provisional='revision_requerida'
           OR c.datos->'coincide' IS DISTINCT FROM 'true'::jsonb
           OR jsonb_typeof(c.datos->'texto_candidato') IS DISTINCT FROM 'string'
           OR nullif(btrim(c.datos->>'texto_candidato'),'') IS NULL
           THEN 'requiere_contraste'
         ELSE 'pendiente_revision'
       END AS estado_preparacion,
       false AS publicacion_autorizada
FROM etl.propuestas p
JOIN etl.fichas f USING(departamento,id_ejecucion,id_ficha)
JOIN etl.caracteristicas c USING(departamento,id_ejecucion,id_ficha)
JOIN public.aportes a ON a.id=p.aporte_id
JOIN public.sitios s ON s.id=p.sitio_operativo AND s.departamento=p.departamento
LEFT JOIN public.sitios_caracteristicas sc ON sc.sitio_id=s.id AND sc.tipo=c.tipo
WHERE a.estado='aprobado' AND a.campo='nuevo_sitio'
  AND c.tipo IN ('monumentos','juego_pelota','edificios','arte_rupestre','plazas');

REVOKE ALL ON etl.candidatos_documentales,etl.candidatos_caracteristicas_documentales
    FROM PUBLIC,anon,authenticated,service_role;
COMMENT ON VIEW etl.candidatos_documentales IS
    'Inventario de textos privados por identificador operativo. Pendiente de revision; destino documentacion es previsto, no implementado.';
COMMENT ON VIEW etl.candidatos_caracteristicas_documentales IS
    'Evidencias privadas y estado provisional independiente de la validacion historica y operativa.';
COMMIT;
