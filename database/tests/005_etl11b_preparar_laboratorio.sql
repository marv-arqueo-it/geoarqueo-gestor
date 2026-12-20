-- SOLO LABORATORIO. No ejecutar en Supabase.
\set ON_ERROR_STOP on
\encoding UTF8

DO $guard$
BEGIN
    IF current_database() <> 'geoarqueo_integracion_pruebas'
       OR current_user <> 'etl_lab_admin'
       OR inet_server_addr() IS DISTINCT FROM '127.0.0.1'::inet
       OR inet_server_port() IS DISTINCT FROM 55432 THEN
        RAISE EXCEPTION 'Destino distinto del laboratorio de integracion';
    END IF;
    IF to_regnamespace('auth') IS NOT NULL OR to_regnamespace('etl') IS NOT NULL
       OR to_regclass('public.sitios') IS NOT NULL THEN
        RAISE EXCEPTION 'Se requiere una base de integracion nueva';
    END IF;
    IF (SELECT count(*) FROM pg_roles WHERE rolname IN ('anon','authenticated','service_role')) <> 3 THEN
        RAISE EXCEPTION 'Roles de laboratorio ausentes';
    END IF;
END;
$guard$;

-- Sustituto MINIMO de Auth para pruebas SQL locales exclusivamente.
BEGIN;
CREATE SCHEMA auth;
CREATE TABLE auth.users (id uuid PRIMARY KEY);
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE SET search_path='' AS $$
    SELECT nullif(current_setting('request.jwt.claim.sub', true),'')::uuid
$$;
REVOKE ALL ON SCHEMA auth FROM PUBLIC;
GRANT USAGE ON SCHEMA auth TO anon, authenticated;
INSERT INTO auth.users(id) VALUES
    ('00000000-0000-4000-8000-000000000011'),
    ('00000000-0000-4000-8000-000000000012');
COMMIT;

\ir ../migrations/001_initial.sql
\ir ../migrations/002_aportes_validacion.sql
\ir ../migrations/003_revision_aportes.sql
\ir ../migrations/004_nuevos_sitios.sql
\ir ../migrations/005_documentacion.sql
\ir ../migrations/006_catalogo_territorial.sql
-- Migracion 007 requiere Storage real; no interviene en este puente.
\ir ../migrations/008_publicacion.sql
\ir ../migrations/009_etl.sql
\ir ../migrations/010_etl_propuestas.sql
\ir ../migrations/011_etl_homonimos.sql
\ir ../migrations/012_etl_revision_lotes.sql
\ir ../migrations/013_etl_territorio.sql
\ir ../migrations/014_etl_publicacion_lotes.sql

BEGIN;
INSERT INTO public.perfiles (id,rol) VALUES
    ('00000000-0000-4000-8000-000000000011','administrador'),
    ('00000000-0000-4000-8000-000000000012','revisor');

-- Inventario SINTETICO; no contiene las fichas reales de Guatemala.
INSERT INTO public.sitios (id,nombre,departamento)
SELECT 'LAB-ETL-'||n, 'Sitio sintetico laboratorio '||n, 'Guatemala'
FROM generate_series(1,110) n;
INSERT INTO public.fuentes(sitio_id,referencia,pagina)
SELECT id,'FUENTE SINTETICA LABORATORIO','1' FROM public.sitios;
INSERT INTO public.publicaciones_sitios(sitio_id,contenido,autorizado_por,justificacion)
VALUES ('LAB-ETL-1','{"id":"LAB-ETL-1","nombre":"PRUEBA SINTETICA"}'::jsonb,
    '00000000-0000-4000-8000-000000000011','Registro sintetico de control');

DO $verificar$
BEGIN
    IF (SELECT count(*) FROM public.sitios) <> 110
       OR (SELECT count(*) FROM public.publicaciones_sitios) <> 1
       OR (SELECT count(*) FROM etl.ejecuciones) <> 0
       OR (SELECT count(*) FROM etl.propuestas) <> 0 THEN
        RAISE EXCEPTION 'Inventario de laboratorio incorrecto';
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_roles r
        WHERE r.rolname IN ('anon','authenticated','service_role')
        AND (
          has_schema_privilege(r.rolname,'etl','USAGE,CREATE')
          OR has_table_privilege(r.rolname,'etl.propuestas','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
          OR has_function_privilege(r.rolname,'etl.preparar_propuestas(text,text,uuid,integer,boolean)','EXECUTE')
        )
    ) THEN
        RAISE EXCEPTION 'Acceso API indebido';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_class WHERE oid='etl.propuestas'::regclass AND relrowsecurity) THEN
        RAISE EXCEPTION 'RLS deshabilitado';
    END IF;
END;
$verificar$;
COMMIT;

SELECT 'LABORATORIO_ETL11B_PREPARADO' AS estado;
