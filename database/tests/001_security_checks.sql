-- Ejecutar desde SQL Editor. No modifica datos.
select c.relname as tabla, c.relrowsecurity as rls_activo
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relname in ('perfiles','sitios','sitios_caracteristicas','fuentes','aportes','auditoria')
order by c.relname;

select tablename, policyname, cmd, roles from pg_policies
where schemaname='public' and tablename in ('perfiles','sitios','sitios_caracteristicas','fuentes','aportes','auditoria')
order by tablename,policyname;

select t.tabla,
has_table_privilege('anon','public.'||t.tabla,'SELECT') as anon_lectura,
has_table_privilege('authenticated','public.'||t.tabla,'UPDATE') as usuario_actualizar,
has_table_privilege('authenticated','public.'||t.tabla,'DELETE') as usuario_eliminar
from unnest(array['perfiles','sitios','sitios_caracteristicas','fuentes','aportes','auditoria']) as t(tabla);

select has_column_privilege('authenticated','public.aportes','valor','INSERT') as puede_proponer,
has_column_privilege('authenticated','public.aportes','estado','INSERT') as puede_fijar_estado,
has_column_privilege('authenticated','public.aportes','autor','INSERT') as puede_fijar_autor;
-- Esperado: true, false, false. Estas comprobaciones no sustituyen pruebas con sesiones reales.
