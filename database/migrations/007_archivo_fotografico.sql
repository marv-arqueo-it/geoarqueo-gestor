BEGIN;
CREATE TABLE public.archivos (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 sitio_id text NOT NULL REFERENCES public.sitios(id),
 colaborador uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id),
 ruta text UNIQUE NOT NULL,
 titulo text NOT NULL CHECK(length(trim(titulo)) BETWEEN 1 AND 250),
 descripcion text NOT NULL CHECK(length(trim(descripcion)) BETWEEN 1 AND 4000),
 tipo text NOT NULL CHECK(tipo IN ('fotografia','plano','croquis','mapa','ilustracion')),
 autor text NOT NULL CHECK(length(trim(autor)) BETWEEN 1 AND 250),
 titular text NOT NULL CHECK(length(trim(titular)) BETWEEN 1 AND 250),
 fuente text NOT NULL CHECK(length(trim(fuente)) BETWEEN 1 AND 2000),
 licencia text NOT NULL CHECK(licencia IN ('pendiente','derechos_reservados','permiso_expreso','CC BY 4.0','CC BY-SA 4.0','CC0','dominio_publico')),
 credito text CHECK(length(credito)<=500),
 evidencia_autorizacion text CHECK(length(evidencia_autorizacion)<=4000),
 fecha_captura date,
 estado text NOT NULL DEFAULT 'pendiente' CHECK(estado IN ('pendiente','aprobado','rechazado')),
 revisor uuid REFERENCES auth.users(id),
 observacion text,
 revisado_en timestamptz,
 creado_en timestamptz NOT NULL DEFAULT now(),
 CHECK(ruta LIKE colaborador::text||'/%')
);
ALTER TABLE public.archivos ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.archivos FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.archivos TO authenticated;
CREATE POLICY archivos_lectura ON public.archivos FOR SELECT TO authenticated USING(public.mi_rol() IS NOT NULL AND (colaborador=auth.uid() OR public.mi_rol() IN ('administrador','revisor')));
INSERT INTO storage.buckets(id,name,public,file_size_limit,allowed_mime_types) VALUES('aportes-privados','aportes-privados',false,5242880,ARRAY['image/jpeg','image/png','image/webp']);
CREATE POLICY geoarch_subir ON storage.objects FOR INSERT TO authenticated WITH CHECK(bucket_id='aportes-privados' AND public.mi_rol() IS NOT NULL AND (storage.foldername(name))[1]=auth.uid()::text AND name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(jpg|png|webp)$');
CREATE POLICY geoarch_leer ON storage.objects FOR SELECT TO authenticated USING(bucket_id='aportes-privados' AND public.mi_rol() IS NOT NULL AND ((storage.foldername(name))[1]=auth.uid()::text OR (public.mi_rol() IN ('administrador','revisor') AND EXISTS(SELECT 1 FROM public.archivos a WHERE a.ruta=name))));
CREATE POLICY geoarch_limpiar ON storage.objects FOR DELETE TO authenticated USING(bucket_id='aportes-privados' AND public.mi_rol() IS NOT NULL AND (storage.foldername(name))[1]=auth.uid()::text AND NOT EXISTS(SELECT 1 FROM public.archivos a WHERE a.ruta=name));
CREATE FUNCTION public.registrar_archivo(p_sitio text,p_ruta text,p_titulo text,p_descripcion text,p_tipo text,p_autor text,p_titular text,p_fuente text,p_licencia text,p_credito text,p_evidencia text,p_fecha date) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE i uuid;
BEGIN
 IF auth.uid() IS NULL OR public.mi_rol() IS NULL THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_ruta IS NULL OR split_part(p_ruta,'/',1)<>auth.uid()::text OR NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='aportes-privados' AND name=p_ruta) THEN RAISE EXCEPTION 'Archivo no disponible'; END IF;
 INSERT INTO public.archivos(sitio_id,ruta,titulo,descripcion,tipo,autor,titular,fuente,licencia,credito,evidencia_autorizacion,fecha_captura) VALUES(p_sitio,p_ruta,trim(p_titulo),trim(p_descripcion),p_tipo,trim(p_autor),trim(p_titular),trim(p_fuente),p_licencia,nullif(trim(p_credito),''),nullif(trim(p_evidencia),''),p_fecha) RETURNING id INTO i;
 RETURN i;
END $$;
CREATE FUNCTION public.revisar_archivo(p_id uuid,p_decision text,p_observacion text) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE a public.archivos%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR coalesce(public.mi_rol(),'') NOT IN ('administrador','revisor') THEN RAISE EXCEPTION 'Acceso denegado' USING ERRCODE='42501'; END IF;
 IF p_decision IS NULL OR p_decision NOT IN ('aprobado','rechazado') OR p_observacion IS NULL OR length(trim(p_observacion)) NOT BETWEEN 1 AND 2000 THEN RAISE EXCEPTION 'Decisión inválida'; END IF;
 SELECT * INTO a FROM public.archivos WHERE id=p_id FOR UPDATE;
 IF NOT FOUND OR a.estado<>'pendiente' THEN RAISE EXCEPTION 'Archivo no disponible para revisión'; END IF;
 IF a.colaborador=auth.uid() THEN RAISE EXCEPTION 'No se permite revisar archivos propios' USING ERRCODE='42501'; END IF;
 IF p_decision='aprobado' AND NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='aportes-privados' AND name=a.ruta) THEN RAISE EXCEPTION 'Original no disponible'; END IF;
 UPDATE public.archivos SET estado=p_decision,revisor=auth.uid(),observacion=trim(p_observacion),revisado_en=now() WHERE id=p_id;
 INSERT INTO public.auditoria(actor,accion,detalle) VALUES(auth.uid(),'archivo_'||p_decision,jsonb_build_object('archivo_id',p_id,'sitio_id',a.sitio_id,'observacion',trim(p_observacion),'publicacion_autorizada',false));
END $$;
REVOKE ALL ON FUNCTION public.registrar_archivo(text,text,text,text,text,text,text,text,text,text,text,date),public.revisar_archivo(uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.registrar_archivo(text,text,text,text,text,text,text,text,text,text,text,date),public.revisar_archivo(uuid,text,text) TO authenticated;
COMMIT;
