begin;
create table public.perfiles (
 id uuid primary key references auth.users(id) on delete cascade,
 rol text not null default 'colaborador' check (rol in ('colaborador','revisor','administrador'))
);
create table public.sitios (
 id text primary key,
 nombre text not null check(length(trim(nombre))>0),
 departamento text not null,
 municipio text, region text, temporalidad text, primer_reporte text, hallazgos text,
 creado_en timestamptz not null default now()
);
create table public.sitios_caracteristicas (
 sitio_id text references public.sitios(id) on delete restrict,
 tipo text check(tipo in ('monumentos','juego_pelota','edificios','arte_rupestre','plazas')),
 estado text not null check(estado in ('documentado','no_identificado','sin_informacion','destruccion_reportada','revision_requerida')),
 evidencia text, primary key(sitio_id,tipo)
);
create table public.fuentes (
 id uuid primary key default gen_random_uuid(),
 sitio_id text not null references public.sitios(id) on delete restrict,
 referencia text not null check(length(trim(referencia))>0), pagina text, url text
);
create table public.aportes (
 id uuid primary key default gen_random_uuid(),
 sitio_id text references public.sitios(id) on delete restrict,
 autor uuid not null default auth.uid() references auth.users(id),
 campo text not null check(campo in ('nuevo_sitio','nombre','municipio','region','temporalidad','primer_reporte','hallazgos','caracteristica','fuente')),
 valor jsonb not null check(jsonb_typeof(valor)='object'),
 fuente text not null check(length(trim(fuente))>0), pagina text,
 estado text not null default 'pendiente' check(estado in ('pendiente','aprobado','rechazado')),
 creado_en timestamptz not null default now(),
 revisor uuid references auth.users(id), revisado_en timestamptz, observacion text,
 check ((campo='nuevo_sitio' and sitio_id is null) or (campo<>'nuevo_sitio' and sitio_id is not null))
);
create table public.auditoria (
 id bigint generated always as identity primary key,
 aporte_id uuid references public.aportes(id),
 actor uuid references auth.users(id), accion text not null, detalle jsonb,
 creado_en timestamptz not null default now()
);
create function public.mi_rol() returns text language sql stable security definer set search_path='' as $$ select rol from public.perfiles where id=auth.uid() $$;
revoke all on function public.mi_rol() from public,anon,authenticated;
grant execute on function public.mi_rol() to authenticated;
alter table public.perfiles enable row level security;
alter table public.sitios enable row level security;
alter table public.sitios_caracteristicas enable row level security;
alter table public.fuentes enable row level security;
alter table public.aportes enable row level security;
alter table public.auditoria enable row level security;
revoke all on public.perfiles,public.sitios,public.sitios_caracteristicas,public.fuentes,public.aportes,public.auditoria from public,anon,authenticated;
grant select on public.perfiles,public.sitios,public.sitios_caracteristicas,public.fuentes,public.aportes,public.auditoria to authenticated;
grant insert(sitio_id,campo,valor,fuente,pagina) on public.aportes to authenticated;
create policy perfil_propio on public.perfiles for select to authenticated using(id=auth.uid());
create policy sitios_lectura on public.sitios for select to authenticated using(public.mi_rol() is not null);
create policy caracteristicas_lectura on public.sitios_caracteristicas for select to authenticated using(public.mi_rol() is not null);
create policy fuentes_lectura on public.fuentes for select to authenticated using(public.mi_rol() is not null);
create policy aportes_lectura on public.aportes for select to authenticated using(public.mi_rol() is not null and (autor=auth.uid() or public.mi_rol() in ('revisor','administrador')));
create policy aportes_insertar on public.aportes for insert to authenticated with check(public.mi_rol() is not null and autor=auth.uid() and estado='pendiente' and revisor is null and revisado_en is null);
create policy auditoria_lectura on public.auditoria for select to authenticated using(public.mi_rol() in ('revisor','administrador'));
commit;
