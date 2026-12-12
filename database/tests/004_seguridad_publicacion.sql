DO $$
DECLARE t text;
BEGIN
 FOREACH t IN ARRAY ARRAY['sitios','fuentes','aportes','archivos','publicaciones_sitios','auditoria','perfiles','cat_departamentos','cat_municipios','sitios_caracteristicas'] LOOP
 IF NOT EXISTS(SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND c.relname=t AND c.relrowsecurity) THEN RAISE EXCEPTION 'RLS ausente: %',t; END IF;
 IF has_table_privilege('anon','public.'||t,'SELECT') THEN RAISE EXCEPTION 'Lectura anónima: %',t; END IF;
 IF has_table_privilege('authenticated','public.'||t,'UPDATE') OR has_table_privilege('authenticated','public.'||t,'DELETE') THEN RAISE EXCEPTION 'Escritura directa: %',t; END IF;
 END LOOP;
 IF NOT EXISTS(SELECT 1 FROM storage.buckets WHERE id='aportes-privados' AND NOT public AND file_size_limit=5242880) THEN RAISE EXCEPTION 'Bucket inseguro o ausente'; END IF;
 IF EXISTS(SELECT 1 FROM public.publicaciones_sitios p CROSS JOIN LATERAL jsonb_object_keys(p.contenido) k WHERE k NOT IN ('id','nombre','departamento','municipio','precision_geografica','geometry')) THEN RAISE EXCEPTION 'Campo no autorizado'; END IF;
 IF EXISTS(SELECT 1 FROM public.publicaciones_sitios WHERE contenido->'geometry' IS DISTINCT FROM 'null'::jsonb) THEN RAISE EXCEPTION 'Geometría no autorizada'; END IF;
 RAISE NOTICE 'PASS controles estructurales; no sustituye pruebas API';
END $$;
