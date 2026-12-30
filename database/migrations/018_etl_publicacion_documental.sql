-- ETL-15E: copia documental pública independiente y explícita.
BEGIN;
CREATE TABLE public.publicaciones_documentales (
 sitio_id text PRIMARY KEY REFERENCES public.publicaciones_sitios(sitio_id) ON DELETE CASCADE,
 contenido jsonb NOT NULL CHECK (jsonb_typeof(contenido)='object'),
 origenes jsonb NOT NULL CHECK (jsonb_typeof(origenes)='object'),
 autorizado_por uuid NOT NULL REFERENCES auth.users(id),
 autorizado_en timestamptz NOT NULL DEFAULT now(),
 justificacion text NOT NULL CHECK (length(btrim(justificacion)) BETWEEN 1 AND 2000)
);
ALTER TABLE public.publicaciones_documentales ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.publicaciones_documentales FROM PUBLIC,anon,authenticated,service_role;

-- Una nueva autorización territorial requiere una nueva decisión documental.
CREATE FUNCTION etl.invalidar_publicacion_documental()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 DELETE FROM public.publicaciones_documentales WHERE sitio_id=NEW.sitio_id;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION etl.invalidar_publicacion_documental() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER invalidar_documentacion_al_reautorizar
 AFTER UPDATE ON public.publicaciones_sitios FOR EACH ROW
 EXECUTE FUNCTION etl.invalidar_publicacion_documental();

-- Solo valores operativos vigentes respaldados por una revisión independiente.
-- No se leen candidatos ni evidencias privadas del ETL para exportar.
CREATE VIEW etl.documentacion_publicable AS
SELECT DISTINCT ON (s.id,a.campo)
 s.id AS sitio_id,a.campo AS clave,'texto'::text AS clase,
 to_jsonb(s)->>a.campo AS valor,a.id AS aporte_id,a.fuente,a.pagina
FROM public.sitios s
JOIN public.aportes a ON a.sitio_id=s.id
WHERE a.estado='aprobado' AND a.revisor<>a.autor
 AND a.campo IN ('region','temporalidad','primer_reporte','hallazgos','antecedentes',
   'historia','arquitectura','distribucion_espacial','bibliografia')
 AND nullif(btrim(to_jsonb(s)->>a.campo),'') IS NOT NULL
 AND (to_jsonb(s)->>a.campo)=a.valor->>'valor'
 AND NOT EXISTS (SELECT 1 FROM public.aportes p WHERE p.sitio_id=s.id
   AND p.campo=a.campo AND p.estado='pendiente')
ORDER BY s.id,a.campo,a.revisado_en DESC NULLS LAST,a.id DESC;
CREATE VIEW etl.caracteristicas_publicables AS
SELECT DISTINCT ON (c.sitio_id,c.tipo)
 c.sitio_id,c.tipo AS clave,'caracteristica'::text AS clase,c.estado AS valor,
 a.id AS aporte_id,a.fuente,a.pagina
FROM public.sitios_caracteristicas c
JOIN public.aportes a ON a.sitio_id=c.sitio_id
WHERE a.campo='caracteristica' AND a.estado='aprobado' AND a.revisor<>a.autor
 AND c.tipo IN ('monumentos','juego_pelota','edificios','arte_rupestre','plazas')
 AND c.estado IN ('documentado','no_identificado','sin_informacion','destruccion_reportada')
 AND c.tipo=a.valor->>'tipo' AND c.estado=a.valor->>'estado'
 AND c.evidencia IS NOT DISTINCT FROM a.valor->>'evidencia'
 AND NOT EXISTS (SELECT 1 FROM public.aportes p WHERE p.sitio_id=c.sitio_id
   AND p.campo='caracteristica' AND p.valor->>'tipo'=c.tipo AND p.estado='pendiente')
ORDER BY c.sitio_id,c.tipo,a.revisado_en DESC NULLS LAST,a.id DESC;
REVOKE ALL ON etl.documentacion_publicable,etl.caracteristicas_publicables FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.listar_publicacion_documental(p_departamento text DEFAULT NULL,p_desplazamiento integer DEFAULT 0)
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
   UNION SELECT sitio_id FROM public.publicaciones_documentales
 ), sitios AS (
   SELECT p.sitio_id AS id,s.nombre,s.departamento,
     d.sitio_id IS NOT NULL AS autorizado
   FROM elegibles e JOIN public.publicaciones_sitios p USING(sitio_id)
   JOIN public.sitios s ON s.id=p.sitio_id
   LEFT JOIN public.publicaciones_documentales d ON d.sitio_id=p.sitio_id
 ), filtro AS (
   SELECT * FROM sitios WHERE departamento=p_departamento
 ), pagina AS (
   SELECT * FROM filtro ORDER BY nombre,id LIMIT 50 OFFSET p_desplazamiento
 )
 SELECT jsonb_build_object('departamentos',
   (SELECT coalesce(jsonb_agg(x.departamento ORDER BY x.departamento),'[]'::jsonb)
      FROM (SELECT DISTINCT departamento FROM sitios) x),
   'sitios',(SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.nombre,x.id),'[]'::jsonb) FROM pagina x),
   'total',(SELECT count(*) FROM filtro),'limite',50) INTO r;
 RETURN r;
END $$;

CREATE FUNCTION public.previsualizar_publicacion_documental(p_id text)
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
   'copia',(SELECT contenido FROM public.publicaciones_documentales WHERE sitio_id=p_id))
 INTO r FROM candidatos c;
 RETURN r;
END $$;

-- Filtro de forma conservador, no reemplaza el control humano de privacidad y derechos.
CREATE FUNCTION etl.texto_publicable(p_texto text,p_max integer)
RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path='' AS $$
 SELECT coalesce(length(btrim(p_texto)) BETWEEN 1 AND p_max
   AND p_texto !~* '(https?://|www[.]|@|aportes-privados|service_role|[a-z]:[\\/]|[0-9]{2,3}[.][0-9]{4,}|[0-9]{1,3}[°º]|[0-9]{6,}[[:space:],;]+[0-9]{6,})',false)
$$;
REVOKE ALL ON FUNCTION etl.texto_publicable(text,integer) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.autorizar_publicacion_documental(
 p_id text,p_campos jsonb,p_caracteristicas jsonb,p_origenes jsonb,
 p_referencia text,p_justificacion text,p_confirmacion boolean
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE actor uuid:=auth.uid(); c record; v jsonb; vista jsonb; n integer; copia jsonb;
BEGIN
 IF actor IS NULL OR coalesce(public.mi_rol(),'')<>'administrador' THEN
   RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_confirmacion IS DISTINCT FROM true
   OR NOT etl.texto_publicable(p_referencia,1500)
   OR coalesce(length(btrim(p_justificacion)),0) NOT BETWEEN 1 AND 2000
   OR jsonb_typeof(p_campos) IS DISTINCT FROM 'object'
   OR jsonb_typeof(p_caracteristicas) IS DISTINCT FROM 'object'
   OR jsonb_typeof(p_origenes) IS DISTINCT FROM 'object' THEN
   RAISE EXCEPTION 'Confirmación, referencia o selección inválida'; END IF;
 n:=(SELECT count(*) FROM jsonb_object_keys(p_campos))+
    (SELECT count(*) FROM jsonb_object_keys(p_caracteristicas));
 IF n NOT BETWEEN 1 AND 14
   OR n<>(SELECT count(*) FROM jsonb_object_keys(p_origenes)) THEN
   RAISE EXCEPTION 'Selección documental inválida'; END IF;
 -- Orden compatible con la autorización territorial y la revisión de aportes.
 PERFORM 1 FROM public.sitios WHERE id=p_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Sitio inexistente'; END IF;
 PERFORM 1 FROM public.publicaciones_sitios WHERE sitio_id=p_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Se requiere autorización territorial vigente'; END IF;
 vista:=public.previsualizar_publicacion_documental(p_id);
 IF vista->>'territorio_vigente' IS DISTINCT FROM 'true' THEN
   RAISE EXCEPTION 'La copia territorial no coincide; revisar autorización territorial'; END IF;
 FOR c IN SELECT key AS clave,value AS valor,'texto'::text AS clase FROM jsonb_each(p_campos)
          UNION ALL SELECT key,value,'caracteristica' FROM jsonb_each(p_caracteristicas)
 LOOP
   SELECT x INTO v FROM jsonb_array_elements(vista->'candidatos') u(x)
   WHERE x->>'clave'=c.clave AND x->>'clase'=c.clase;
   IF NOT FOUND OR p_origenes->>c.clave IS DISTINCT FROM v->>'aporte_id'
      OR jsonb_typeof(c.valor) IS DISTINCT FROM 'string'
      OR (c.clase='texto' AND NOT etl.texto_publicable(c.valor#>>'{}',5000))
      OR (c.clase='caracteristica' AND c.valor#>>'{}' IS DISTINCT FROM v->>'valor') THEN
      RAISE EXCEPTION 'Campo no autorizado, valor inválido o revisión desactualizada: %',c.clave;
   END IF;
 END LOOP;
 -- No se trasladan fuentes crudas, evidencia, coordenadas, rutas, autor ni metadatos.
 copia:=jsonb_build_object('id',p_id,'campos',p_campos,
   'caracteristicas',p_caracteristicas,'referencia',btrim(p_referencia));
 INSERT INTO public.publicaciones_documentales(sitio_id,contenido,origenes,autorizado_por,autorizado_en,justificacion)
 VALUES(p_id,copia,p_origenes,actor,now(),btrim(p_justificacion))
 ON CONFLICT(sitio_id) DO UPDATE SET contenido=excluded.contenido,origenes=excluded.origenes,
   autorizado_por=excluded.autorizado_por,autorizado_en=excluded.autorizado_en,justificacion=excluded.justificacion;
 INSERT INTO public.auditoria(actor,accion,detalle) VALUES(actor,'publicacion_documental_autorizada',
   jsonb_build_object('sitio_id',p_id,'origenes',p_origenes,'justificacion',btrim(p_justificacion),'campos',n));
END $$;

CREATE FUNCTION public.revocar_publicacion_documental(p_id text,p_justificacion text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF auth.uid() IS NULL OR coalesce(public.mi_rol(),'')<>'administrador' THEN
   RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF coalesce(length(btrim(p_justificacion)),0) NOT BETWEEN 1 AND 2000 THEN
   RAISE EXCEPTION 'Justificación obligatoria'; END IF;
 DELETE FROM public.publicaciones_documentales WHERE sitio_id=p_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'No hay autorización documental vigente'; END IF;
 INSERT INTO public.auditoria(actor,accion,detalle) VALUES(auth.uid(),'publicacion_documental_revocada',
   jsonb_build_object('sitio_id',p_id,'justificacion',btrim(p_justificacion)));
END $$;

CREATE FUNCTION public.exportar_documentacion_autorizada()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF auth.uid() IS NULL OR coalesce(public.mi_rol(),'')<>'administrador' THEN
   RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 -- Reutilizar la validación de las copias territoriales, sin cambiar su formato.
 PERFORM public.exportar_sitios_autorizados();
 RETURN (SELECT coalesce(jsonb_agg(jsonb_build_object('id',d.sitio_id,
    'campos',d.contenido->'campos','caracteristicas',d.contenido->'caracteristicas',
    'referencia',d.contenido->'referencia') ORDER BY d.sitio_id),'[]'::jsonb)
    FROM public.publicaciones_documentales d JOIN public.publicaciones_sitios p USING(sitio_id));
END $$;
REVOKE ALL ON FUNCTION public.listar_publicacion_documental(text,integer),
 public.previsualizar_publicacion_documental(text),
 public.autorizar_publicacion_documental(text,jsonb,jsonb,jsonb,text,text,boolean),
 public.revocar_publicacion_documental(text,text),public.exportar_documentacion_autorizada()
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.listar_publicacion_documental(text,integer),
 public.previsualizar_publicacion_documental(text),
 public.autorizar_publicacion_documental(text,jsonb,jsonb,jsonb,text,text,boolean),
 public.revocar_publicacion_documental(text,text),public.exportar_documentacion_autorizada() TO authenticated;
COMMIT;
