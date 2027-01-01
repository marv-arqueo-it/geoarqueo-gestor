-- ETL-16A: edición segura, autorización documental agrupada y diagnóstico de calidad.
BEGIN;
CREATE OR REPLACE FUNCTION public.previsualizar_publicacion_documental(p_id text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE r jsonb; p public.publicaciones_sitios%ROWTYPE; s public.sitios%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR coalesce(public.mi_rol(),'')<>'administrador' THEN
   RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 SELECT * INTO p FROM public.publicaciones_sitios WHERE sitio_id=p_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Se requiere autorización territorial vigente'; END IF;
 SELECT * INTO STRICT s FROM public.sitios WHERE id=p_id;
 WITH candidatos AS (
   SELECT * FROM etl.documentacion_publicable WHERE sitio_id=p_id
   UNION ALL SELECT * FROM etl.caracteristicas_publicables WHERE sitio_id=p_id
 )
 SELECT jsonb_build_object('id',p_id,'nombre',s.nombre,'departamento',s.departamento,
   'territorio_vigente',s.nombre IS NOT DISTINCT FROM p.contenido->>'nombre'
       AND s.departamento IS NOT DISTINCT FROM p.contenido->>'departamento'
       AND s.municipio IS NOT DISTINCT FROM p.contenido->>'municipio',
   'candidatos',coalesce(jsonb_agg(to_jsonb(c) ORDER BY c.clase,c.clave),'[]'::jsonb),
   'copia',(SELECT contenido FROM public.publicaciones_documentales WHERE sitio_id=p_id),
   'origenes_copia',coalesce((SELECT origenes FROM public.publicaciones_documentales WHERE sitio_id=p_id),'{}'::jsonb),
   'version_copia',md5(jsonb_build_object('territorio',p.contenido,
      'fecha_territorial',extract(epoch FROM p.autorizado_en),
      'documento',(SELECT jsonb_build_object('contenido',d.contenido,'origenes',d.origenes,
         'fecha',extract(epoch FROM d.autorizado_en)) FROM public.publicaciones_documentales d WHERE d.sitio_id=p_id))::text))
 INTO r FROM candidatos c;
 RETURN r;
END $$;


CREATE OR REPLACE FUNCTION etl.texto_publicable(p_texto text,p_max integer)
RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path='' AS $$
 SELECT coalesce(length(btrim(p_texto)) BETWEEN 1 AND p_max
   AND lower(btrim(p_texto)) NOT IN ('autorizo','autorizado','autorizada','prueba','test','texto de prueba','pendiente','sin referencia')
   AND p_texto !~* '(https?://|www[.]|@|aportes-privados|service_role|[a-z]:[\\/]|[0-9]{2,3}[.][0-9]{4,}|[0-9]{1,3}[°º]|[0-9]{6,}[[:space:],;]+[0-9]{6,})',false)
$$;
REVOKE ALL ON FUNCTION etl.texto_publicable(text,integer) FROM PUBLIC,anon,authenticated,service_role;


CREATE FUNCTION etl.nombre_requiere_revision(p_nombre text)
RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path='' AS $$
 SELECT coalesce(length(btrim(p_nombre)) NOT BETWEEN 1 AND 100
    OR p_nombre ~ '[\r\n]' OR lower(btrim(p_nombre)) IN ('prueba','test','sin nombre','sin identificar'),true)
$$;
REVOKE ALL ON FUNCTION etl.nombre_requiere_revision(text) FROM PUBLIC,anon,authenticated,service_role;

-- El editor conserva la copia anterior solo para el mismo origen revisado.
-- El lote contiene decisiones explícitas de cada ficha, no copia candidatos.
-- El token vincula territorio y copia pública anterior; bloquea edición obsoleta.
CREATE FUNCTION public.autorizar_lote_documental_publico(p_lote jsonb,p_confirmacion boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v jsonb; vista jsonb; n integer; sid text;
BEGIN
 IF auth.uid() IS NULL OR coalesce(public.mi_rol(),'')<>'administrador' THEN
    RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_confirmacion IS DISTINCT FROM true OR jsonb_typeof(p_lote) IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'Lote o confirmación inválidos'; END IF;
 n:=jsonb_array_length(p_lote);
 IF n NOT BETWEEN 1 AND 20 THEN RAISE EXCEPTION 'Seleccione entre 1 y 20 fichas'; END IF;
 FOR v IN SELECT x FROM jsonb_array_elements(p_lote) u(x) LOOP
   IF jsonb_typeof(v) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Ficha inválida'; END IF;
   IF (SELECT count(*) FROM jsonb_object_keys(v))<>7
     OR NOT (v ?& ARRAY['id','campos','caracteristicas','origenes','referencia','justificacion','version_copia'])
     OR jsonb_typeof(v->'id') IS DISTINCT FROM 'string'
     OR jsonb_typeof(v->'version_copia') IS DISTINCT FROM 'string'
     OR v->>'version_copia' !~ '^[0-9a-f]{32}$'
     OR jsonb_typeof(v->'referencia') IS DISTINCT FROM 'string'
     OR jsonb_typeof(v->'justificacion') IS DISTINCT FROM 'string'
     OR jsonb_typeof(v->'campos') IS DISTINCT FROM 'object'
     OR jsonb_typeof(v->'caracteristicas') IS DISTINCT FROM 'object'
     OR jsonb_typeof(v->'origenes') IS DISTINCT FROM 'object' THEN
     RAISE EXCEPTION 'Esquema de decisión inválido'; END IF;
 END LOOP;
 IF (SELECT count(DISTINCT x->>'id') FROM jsonb_array_elements(p_lote) u(x))<>n THEN
   RAISE EXCEPTION 'Identificador duplicado en lote'; END IF;
 FOR v IN SELECT x FROM jsonb_array_elements(p_lote) u(x) ORDER BY x->>'id' LOOP
   sid:=v->>'id';
   PERFORM 1 FROM public.sitios WHERE id=sid FOR UPDATE;
   IF NOT FOUND THEN RAISE EXCEPTION 'Sitio inexistente'; END IF;
   PERFORM 1 FROM public.publicaciones_sitios WHERE sitio_id=sid FOR UPDATE;
   IF NOT FOUND THEN RAISE EXCEPTION 'Se requiere autorización territorial vigente'; END IF;
   PERFORM 1 FROM public.publicaciones_documentales WHERE sitio_id=sid FOR UPDATE;
   vista:=public.previsualizar_publicacion_documental(sid);
   IF vista->>'version_copia' IS DISTINCT FROM v->>'version_copia' THEN
     RAISE EXCEPTION 'La copia autorizada cambió; volver a consultar la ficha' USING ERRCODE='40001'; END IF;
   IF etl.nombre_requiere_revision(vista->>'nombre') THEN
     RAISE EXCEPTION 'Nombre requiere contraste antes de autorizar documentación: %',sid; END IF;
   PERFORM public.autorizar_publicacion_documental(sid,v->'campos',v->'caracteristicas',
     v->'origenes',v->>'referencia',v->>'justificacion',true);
 END LOOP;
 RETURN jsonb_build_object('autorizadas',n,'publicacion_automatica',false);
END $$;

-- Alertas no son correcciones ni fusiones automáticas.
CREATE VIEW etl.alertas_calidad_departamental AS
WITH nombres AS (
 SELECT s.id,s.departamento,s.nombre,
   translate(lower(regexp_replace(btrim(s.nombre),'[[:space:]]+',' ','g')),'áéíóúüñ','aeiouun') AS normalizado,
   p.contenido AS territorio
 FROM public.sitios s LEFT JOIN public.publicaciones_sitios p ON p.sitio_id=s.id
), repetidos AS (
 SELECT departamento,normalizado FROM nombres GROUP BY departamento,normalizado HAVING count(*)>1
)
SELECT n.id AS sitio_id,n.departamento,'NOMBRE_REVISAR'::text AS control,
   'Nombre largo, vacío, de prueba o con salto de línea; contrastar documento'::text AS detalle
FROM nombres n WHERE etl.nombre_requiere_revision(n.nombre)
UNION ALL
SELECT n.id,n.departamento,'NOMBRE_REPETIDO','Coincidencia nominal normalizada; puede ser homónimo legítimo'
FROM nombres n JOIN repetidos r USING(departamento,normalizado)
UNION ALL
SELECT n.id,n.departamento,'NOMBRE_PUBLICO_DIFIERE','Nombre operativo distinto de la copia pública; revisar antes de reautorizar'
FROM nombres n WHERE n.territorio IS NOT NULL AND n.nombre IS DISTINCT FROM n.territorio->>'nombre'
UNION ALL
SELECT s.id,s.departamento,'MUNICIPIO_PENDIENTE','Municipio no determinado; no asignar automáticamente'
FROM public.sitios s WHERE s.municipio IS NULL;
REVOKE ALL ON etl.alertas_calidad_departamental FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.informe_calidad_departamental(p_departamento text DEFAULT NULL,p_desplazamiento integer DEFAULT 0)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE r jsonb;
BEGIN
 IF auth.uid() IS NULL OR coalesce(public.mi_rol(),'')<>'administrador' THEN
   RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_desplazamiento IS NULL OR p_desplazamiento NOT BETWEEN 0 AND 1000000 THEN
   RAISE EXCEPTION 'Desplazamiento inválido'; END IF;
 WITH elegibles AS (
   SELECT sitio_id FROM etl.documentacion_publicable
   UNION SELECT sitio_id FROM etl.caracteristicas_publicables
 ), grupos AS (
   SELECT s.departamento,count(*) AS sitios,
     count(*) FILTER(WHERE s.municipio IS NOT NULL) AS con_municipio,
     count(p.sitio_id) AS territoriales_autorizadas,
     count(d.sitio_id) AS documentales_autorizadas,
     count(*) FILTER(WHERE e.sitio_id IS NOT NULL AND p.sitio_id IS NOT NULL AND d.sitio_id IS NULL)
       AS disponibles_para_autorizar
   FROM public.sitios s
   LEFT JOIN elegibles e ON e.sitio_id=s.id
   LEFT JOIN public.publicaciones_sitios p ON p.sitio_id=s.id
   LEFT JOIN public.publicaciones_documentales d ON d.sitio_id=s.id
   GROUP BY s.departamento
 ), alertas AS (
   SELECT a.sitio_id,a.departamento,a.control,a.detalle,
    CASE WHEN etl.nombre_requiere_revision(s.nombre) THEN '[Nombre requiere contraste]' ELSE s.nombre END AS nombre
   FROM etl.alertas_calidad_departamental a JOIN public.sitios s ON s.id=a.sitio_id
   WHERE a.departamento=p_departamento
 ), pagina AS (
   SELECT * FROM alertas ORDER BY control,nombre,sitio_id LIMIT 50 OFFSET p_desplazamiento
 )
 SELECT jsonb_build_object('departamentos',(SELECT coalesce(jsonb_agg(to_jsonb(g) ORDER BY g.departamento),'[]'::jsonb) FROM grupos g),
    'alertas',(SELECT coalesce(jsonb_agg(to_jsonb(a) ORDER BY a.control,a.nombre,a.sitio_id),'[]'::jsonb) FROM pagina a),
    'total_alertas',(SELECT count(*) FROM alertas),'limite',50) INTO r;
 RETURN r;
END $$;

REVOKE ALL ON FUNCTION public.autorizar_lote_documental_publico(jsonb,boolean),
 public.informe_calidad_departamental(text,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.autorizar_lote_documental_publico(jsonb,boolean),
 public.informe_calidad_departamental(text,integer) TO authenticated;
COMMIT;
