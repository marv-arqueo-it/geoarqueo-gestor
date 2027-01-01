-- ETL-16B.1: exportación de instantáneas autorizadas, sin escritura.
BEGIN;
CREATE TABLE etl.exportadores_geoportal (
 usuario_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
 activo boolean NOT NULL DEFAULT true,
 creado_en timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE etl.exportadores_geoportal ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON etl.exportadores_geoportal FROM PUBLIC,anon,authenticated,service_role;
COMMENT ON TABLE etl.exportadores_geoportal IS 'Lista privada de cuentas Auth sin perfil operativo, gestionada solo por administración SQL.';
CREATE FUNCTION etl.copia_territorial_publica()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $$
DECLARE resultado jsonb;
BEGIN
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
REVOKE ALL ON FUNCTION etl.copia_territorial_publica() FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.exportar_geoportal_sincronizado()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE territorio jsonb; documentos jsonb; d record; c record; n integer;
BEGIN
 IF auth.uid() IS NULL OR public.mi_rol() IS NOT NULL OR NOT EXISTS (
   SELECT 1 FROM etl.exportadores_geoportal e WHERE e.usuario_id=auth.uid() AND e.activo
 ) THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 territorio:=etl.copia_territorial_publica();
 -- El nombre ya autorizado conserva su identidad; no se admiten patrones sensibles.
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(territorio) u(x)
    WHERE NOT etl.texto_publicable(x->>'nombre',5000)) THEN
   RAISE EXCEPTION 'Copia territorial requiere contraste antes de sincronizar';
 END IF;
 FOR d IN SELECT sitio_id,contenido FROM public.publicaciones_documentales LOOP
   IF jsonb_typeof(d.contenido) IS DISTINCT FROM 'object'
      OR d.contenido->>'id' IS DISTINCT FROM d.sitio_id
      OR jsonb_typeof(d.contenido->'campos') IS DISTINCT FROM 'object'
      OR jsonb_typeof(d.contenido->'caracteristicas') IS DISTINCT FROM 'object'
      OR jsonb_typeof(d.contenido->'referencia') IS DISTINCT FROM 'string'
      OR NOT etl.texto_publicable(d.contenido->>'referencia',1500)
      OR NOT EXISTS(SELECT 1 FROM public.publicaciones_sitios p WHERE p.sitio_id=d.sitio_id)
      THEN RAISE EXCEPTION 'Copia documental requiere contraste antes de sincronizar'; END IF;
   IF (SELECT count(*) FROM jsonb_object_keys(d.contenido))<>4 THEN
      RAISE EXCEPTION 'Esquema documental inválido'; END IF;
   n:=(SELECT count(*) FROM jsonb_object_keys(d.contenido->'campos'))+
      (SELECT count(*) FROM jsonb_object_keys(d.contenido->'caracteristicas'));
   IF n NOT BETWEEN 1 AND 14 THEN RAISE EXCEPTION 'Selección documental inválida'; END IF;
   FOR c IN SELECT key,value FROM jsonb_each(d.contenido->'campos') LOOP
     IF c.key NOT IN ('region','temporalidad','primer_reporte','hallazgos','antecedentes',
         'historia','arquitectura','distribucion_espacial','bibliografia')
        OR jsonb_typeof(c.value) IS DISTINCT FROM 'string'
        OR NOT etl.texto_publicable(c.value#>>'{}',5000)
       THEN RAISE EXCEPTION 'Campo documental requiere contraste antes de sincronizar'; END IF;
   END LOOP;
   FOR c IN SELECT key,value FROM jsonb_each(d.contenido->'caracteristicas') LOOP
     IF c.key NOT IN ('monumentos','juego_pelota','edificios','arte_rupestre','plazas')
        OR jsonb_typeof(c.value) IS DISTINCT FROM 'string'
        OR c.value#>>'{}' NOT IN ('documentado','no_identificado','sin_informacion','destruccion_reportada')
       THEN RAISE EXCEPTION 'Característica documental inválida'; END IF;
   END LOOP;
 END LOOP;
 SELECT coalesce(jsonb_agg(jsonb_build_object('id',pd.sitio_id,'campos',pd.contenido->'campos',
    'caracteristicas',pd.contenido->'caracteristicas','referencia',pd.contenido->'referencia')
    ORDER BY pd.sitio_id),'[]'::jsonb) INTO documentos
 FROM public.publicaciones_documentales pd JOIN public.publicaciones_sitios p USING(sitio_id);
 RETURN jsonb_build_object('version',1,'territorial',territorio,'documental',documentos);
END $$;
REVOKE ALL ON FUNCTION public.exportar_geoportal_sincronizado() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.exportar_geoportal_sincronizado() TO authenticated;
COMMIT;
