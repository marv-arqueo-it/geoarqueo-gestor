-- ETL-14: autorizaciones públicas explícitas, por lote y con vista previa.
-- No publica en GitHub, no modifica fuentes ni datos del ETL.
BEGIN;

CREATE OR REPLACE FUNCTION public.autorizar_publicacion_sitio(p_id text,p_justificacion text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v jsonb; actor uuid:=auth.uid();
BEGIN
 IF actor IS NULL OR coalesce(public.mi_rol(),'')<>'administrador' THEN
   RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_justificacion IS NULL OR length(btrim(p_justificacion)) NOT BETWEEN 1 AND 2000 THEN
   RAISE EXCEPTION 'Justificación obligatoria'; END IF;
 SELECT jsonb_build_object('id',id,'nombre',nombre,'departamento',departamento,
   'municipio',municipio,'precision_geografica',
   CASE WHEN municipio IS NULL THEN 'departamental' ELSE 'municipal' END,
   'geometry',NULL)
 INTO v FROM public.sitios WHERE id=p_id FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Sitio inexistente'; END IF;
 IF NOT coalesce(public.territorio_valido(v->>'departamento',v->>'municipio'),false)
    OR nullif(btrim(v->>'nombre'),'') IS NULL THEN
   RAISE EXCEPTION 'Sitio sin identidad o territorio válido'; END IF;
 INSERT INTO public.publicaciones_sitios(sitio_id,contenido,autorizado_por,autorizado_en,justificacion)
 VALUES(p_id,v,actor,now(),btrim(p_justificacion)) ON CONFLICT(sitio_id) DO UPDATE
 SET contenido=excluded.contenido,autorizado_por=excluded.autorizado_por,
     autorizado_en=excluded.autorizado_en,justificacion=excluded.justificacion;
 INSERT INTO public.auditoria(actor,accion,detalle) VALUES(actor,'publicacion_autorizada',
   jsonb_build_object('sitio_id',p_id,'justificacion',btrim(p_justificacion),
   'precision_geografica',v->>'precision_geografica'));
END $$;

-- La exportación toma exclusivamente la copia autorizada, nunca los datos
-- operativos vigentes ni las tablas privadas. Una copia inválida bloquea
-- toda la exportación. Se admite el literal municipal legado con municipio nulo.
CREATE OR REPLACE FUNCTION public.exportar_sitios_autorizados()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE resultado jsonb;
BEGIN
 IF auth.uid() IS NULL OR coalesce(public.mi_rol(),'')<>'administrador' THEN
   RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF EXISTS (SELECT 1 FROM public.publicaciones_sitios p
   WHERE jsonb_typeof(p.contenido) IS DISTINCT FROM 'object'
      OR p.contenido->>'id' IS DISTINCT FROM p.sitio_id
      OR jsonb_typeof(p.contenido->'nombre') IS DISTINCT FROM 'string'
      OR nullif(btrim(p.contenido->>'nombre'),'') IS NULL
      OR jsonb_typeof(p.contenido->'departamento') IS DISTINCT FROM 'string'
      OR coalesce(jsonb_typeof(p.contenido->'municipio'),'') NOT IN ('null','string')
      OR NOT coalesce(public.territorio_valido(p.contenido->>'departamento',p.contenido->>'municipio'),false)
      OR p.contenido->'geometry' IS DISTINCT FROM 'null'::jsonb
      OR coalesce(p.contenido->>'precision_geografica','') NOT IN ('municipal','departamental')
      OR (p.contenido->>'municipio' IS NOT NULL AND p.contenido->>'precision_geografica'<>'municipal')
      OR (p.contenido->>'municipio' IS NOT NULL AND nullif(btrim(p.contenido->>'municipio'),'') IS NULL)
 ) THEN RAISE EXCEPTION 'Hay una copia autorizada inválida; revisar Publicaciones antes de exportar'; END IF;
 SELECT coalesce(jsonb_agg(jsonb_build_object('id',p.sitio_id,
     'nombre',p.contenido->'nombre','departamento',p.contenido->'departamento',
     'municipio',p.contenido->'municipio',
     'precision_geografica',CASE WHEN p.contenido->>'municipio' IS NULL THEN 'departamental' ELSE 'municipal' END,
     'geometry',NULL) ORDER BY p.sitio_id),'[]'::jsonb)
 INTO resultado FROM public.publicaciones_sitios p;
 RETURN resultado;
END $$;

-- Candidatos sin una autorización previa. Se conserva el identificador
-- operativo (incluidos homónimos) y se excluyen decisiones territoriales
-- pendientes, identidades pendientes y concordancias aún sin validar.
CREATE VIEW etl.candidatos_publicacion AS
SELECT p.departamento,p.id_ejecucion,p.id_ficha,f.numero_extraccion,s.id AS sitio_id,
 jsonb_build_object('id',s.id,'nombre',s.nombre,'departamento',s.departamento,
   'municipio',s.municipio,'precision_geografica',
   CASE WHEN s.municipio IS NULL THEN 'departamental' ELSE 'municipal' END,
   'geometry',NULL) AS contenido
FROM etl.propuestas p
JOIN etl.fichas f USING(departamento,id_ejecucion,id_ficha)
JOIN public.aportes a ON a.id=p.aporte_id
JOIN public.sitios s ON s.id=p.sitio_operativo AND s.departamento=p.departamento
WHERE a.campo='nuevo_sitio' AND a.estado='aprobado' AND a.revisor<>a.autor
 AND nullif(btrim(s.nombre),'') IS NOT NULL
 AND coalesce(public.territorio_valido(s.departamento,s.municipio),false)
 AND EXISTS (SELECT 1 FROM public.fuentes x WHERE x.sitio_id=s.id)
 AND NOT EXISTS (SELECT 1 FROM public.publicaciones_sitios b WHERE b.sitio_id=s.id)
 AND NOT EXISTS (SELECT 1 FROM public.aportes ap WHERE ap.sitio_id=s.id
     AND ap.estado='pendiente' AND ap.campo IN ('nombre','departamento','municipio'))
 AND (
    (s.municipio IS NULL AND
        (f.datos #>> '{territorio_historico,estado}') IS DISTINCT FROM 'concordancia')
    OR (s.municipio IS NOT NULL AND EXISTS (
        SELECT 1 FROM public.aportes t WHERE t.sitio_id=s.id
        AND t.estado='aprobado' AND t.revisor<>t.autor
        AND ((t.campo='departamento' AND t.valor->>'departamento'=s.departamento
              AND t.valor->>'municipio'=s.municipio)
             OR (t.campo='municipio' AND t.valor->>'valor'=s.municipio))
    ))
 );
REVOKE ALL ON etl.candidatos_publicacion FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.listar_etl_publicacion(
 p_departamento text DEFAULT NULL,p_ejecucion text DEFAULT NULL,p_desplazamiento integer DEFAULT 0
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE lotes jsonb; filas jsonb; total integer;
BEGIN
 IF auth.uid() IS NULL OR coalesce(public.mi_rol(),'')<>'administrador' THEN
   RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF (p_departamento IS NULL)<>(p_ejecucion IS NULL)
    OR p_desplazamiento IS NULL OR p_desplazamiento NOT BETWEEN 0 AND 1000000 THEN
   RAISE EXCEPTION 'Filtro inválido'; END IF;
 SELECT coalesce(jsonb_agg(to_jsonb(l) ORDER BY l.departamento,l.id_ejecucion),'[]'::jsonb)
 INTO lotes FROM (
   SELECT c.departamento,c.id_ejecucion,count(*) AS pendientes,
    count(*) FILTER(WHERE c.contenido->>'precision_geografica'='municipal') AS municipales,
    count(*) FILTER(WHERE c.contenido->>'precision_geografica'='departamental') AS departamentales
   FROM etl.candidatos_publicacion c GROUP BY c.departamento,c.id_ejecucion
 ) l;
 SELECT count(*) INTO total FROM etl.candidatos_publicacion c
 WHERE (c.departamento,c.id_ejecucion)=(p_departamento,p_ejecucion);
 SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.numero_extraccion,x.sitio_id),'[]'::jsonb)
 INTO filas FROM (
   SELECT c.id_ficha,c.numero_extraccion,c.sitio_id,c.contenido
   FROM etl.candidatos_publicacion c
   WHERE (c.departamento,c.id_ejecucion)=(p_departamento,p_ejecucion)
   ORDER BY c.numero_extraccion,c.sitio_id LIMIT 100 OFFSET p_desplazamiento
 ) x;
 RETURN jsonb_build_object('lotes',lotes,'fichas',filas,'total',total,'limite',100);
END $$;

CREATE FUNCTION public.autorizar_lote_etl(
 p_departamento text,p_ejecucion text,p_seleccion jsonb,p_justificacion text,
 p_permitir_departamental boolean DEFAULT false
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE n integer; bloqueadas integer; rec jsonb; c jsonb; municipales integer:=0; departamentales integer:=0;
BEGIN
 IF auth.uid() IS NULL OR coalesce(public.mi_rol(),'')<>'administrador' THEN
   RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_departamento IS NULL OR p_ejecucion IS NULL
    OR jsonb_typeof(p_seleccion) IS DISTINCT FROM 'array'
    OR p_justificacion IS NULL OR length(btrim(p_justificacion)) NOT BETWEEN 1 AND 2000
    OR p_permitir_departamental IS NULL THEN RAISE EXCEPTION 'Selección o justificación inválida'; END IF;
 n:=jsonb_array_length(p_seleccion);
 IF n NOT BETWEEN 1 AND 100 OR (SELECT count(DISTINCT x->>'id') FROM jsonb_array_elements(p_seleccion) u(x))<>n THEN
   RAISE EXCEPTION 'Selección repetida, vacía o demasiado grande'; END IF;
 -- Bloquea el catálogo operativo para comprobar la misma copia que vio el
 -- administrador. La decisión individual existente registra cada auditoría.
 PERFORM s.id FROM public.sitios s JOIN etl.propuestas p ON p.sitio_operativo=s.id
 WHERE (p.departamento,p.id_ejecucion)=(p_departamento,p_ejecucion)
 AND s.id IN (SELECT x->>'id' FROM jsonb_array_elements(p_seleccion) u(x))
 ORDER BY s.id FOR UPDATE OF s;
 GET DIAGNOSTICS bloqueadas=ROW_COUNT;
 IF bloqueadas<>n THEN RAISE EXCEPTION 'Selección fuera del lote'; END IF;
 FOR rec IN SELECT x FROM jsonb_array_elements(p_seleccion) u(x) ORDER BY x->>'id' LOOP
   SELECT v.contenido INTO c FROM etl.candidatos_publicacion v
   WHERE (v.departamento,v.id_ejecucion)=(p_departamento,p_ejecucion)
     AND v.sitio_id=rec->>'id';
   IF NOT FOUND OR c IS DISTINCT FROM rec THEN
     RAISE EXCEPTION 'La ficha no es elegible, ya fue autorizada o cambió la vista previa: %',rec->>'id';
   END IF;
   IF c->>'precision_geografica'='departamental' THEN
      IF NOT p_permitir_departamental THEN
        RAISE EXCEPTION 'Se requiere autorización expresa de precisión departamental'; END IF;
      departamentales:=departamentales+1;
   ELSE municipales:=municipales+1;
   END IF;
   PERFORM public.autorizar_publicacion_sitio(rec->>'id',p_justificacion);
 END LOOP;
 RETURN jsonb_build_object('autorizadas',n,'municipales',municipales,'departamentales',departamentales,
     'geoportal_actualizado',false);
END $$;

REVOKE ALL ON FUNCTION public.listar_etl_publicacion(text,text,integer),
 public.autorizar_lote_etl(text,text,jsonb,text,boolean),
 public.autorizar_publicacion_sitio(text,text),public.exportar_sitios_autorizados()
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.listar_etl_publicacion(text,text,integer),
 public.autorizar_lote_etl(text,text,jsonb,text,boolean),
 public.autorizar_publicacion_sitio(text,text),public.exportar_sitios_autorizados() TO authenticated;
COMMIT;
