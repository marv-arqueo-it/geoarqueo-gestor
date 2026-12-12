BEGIN;
CREATE TABLE public.publicaciones_sitios(
 sitio_id text PRIMARY KEY REFERENCES public.sitios(id),
 contenido jsonb NOT NULL,
 autorizado_por uuid NOT NULL REFERENCES auth.users(id),
 autorizado_en timestamptz NOT NULL DEFAULT now(),
 justificacion text NOT NULL
);
ALTER TABLE public.publicaciones_sitios ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.publicaciones_sitios FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.publicaciones_sitios TO authenticated;
CREATE POLICY publicaciones_lectura ON public.publicaciones_sitios FOR SELECT TO authenticated USING(public.mi_rol() IN ('administrador','revisor'));
CREATE FUNCTION public.autorizar_publicacion_sitio(p_id text,p_justificacion text) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v jsonb;
BEGIN
 IF coalesce(public.mi_rol(),'')<>'administrador' THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_justificacion IS NULL OR length(trim(p_justificacion)) NOT BETWEEN 1 AND 2000 THEN RAISE EXCEPTION 'Justificación obligatoria'; END IF;
 SELECT jsonb_build_object('id',id,'nombre',nombre,'departamento',departamento,'municipio',municipio,'precision_geografica','municipal','geometry',NULL) INTO v FROM public.sitios WHERE id=p_id FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Sitio inexistente'; END IF;
 INSERT INTO public.publicaciones_sitios VALUES(p_id,v,auth.uid(),now(),trim(p_justificacion)) ON CONFLICT(sitio_id) DO UPDATE SET contenido=excluded.contenido,autorizado_por=excluded.autorizado_por,autorizado_en=excluded.autorizado_en,justificacion=excluded.justificacion;
 INSERT INTO public.auditoria(actor,accion,detalle) VALUES(auth.uid(),'publicacion_autorizada',jsonb_build_object('sitio_id',p_id,'justificacion',p_justificacion));
END $$;
CREATE FUNCTION public.revocar_publicacion_sitio(p_id text,p_justificacion text) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF coalesce(public.mi_rol(),'')<>'administrador' THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_justificacion IS NULL OR length(trim(p_justificacion)) NOT BETWEEN 1 AND 2000 THEN RAISE EXCEPTION 'Justificación obligatoria'; END IF;
 DELETE FROM public.publicaciones_sitios WHERE sitio_id=p_id;
 INSERT INTO public.auditoria(actor,accion,detalle) VALUES(auth.uid(),'publicacion_revocada',jsonb_build_object('sitio_id',p_id,'justificacion',p_justificacion));
END $$;
CREATE FUNCTION public.exportar_sitios_autorizados() RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF coalesce(public.mi_rol(),'')<>'administrador' THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 RETURN (SELECT coalesce(jsonb_agg(contenido ORDER BY sitio_id),'[]'::jsonb) FROM public.publicaciones_sitios);
END $$;
REVOKE ALL ON FUNCTION public.autorizar_publicacion_sitio(text,text),public.revocar_publicacion_sitio(text,text),public.exportar_sitios_autorizados() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.autorizar_publicacion_sitio(text,text),public.revocar_publicacion_sitio(text,text),public.exportar_sitios_autorizados() TO authenticated;
COMMIT;
