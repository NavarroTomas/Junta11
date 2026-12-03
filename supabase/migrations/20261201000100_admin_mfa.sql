-- Administrative access is bound to a live Supabase session and verified TOTP.
create table private.admin_activity (
  session_id uuid primary key references auth.sessions(id) on delete cascade,
  last_seen timestamptz not null
);
revoke all on private.admin_activity from public, anon, authenticated;
alter table private.admin_activity enable row level security;

create function private.admin_session_valid() returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce(auth.jwt()->>'aal' = 'aal2', false) and exists (
    select 1 from auth.sessions s join private.admin_activity a on a.session_id=s.id
    where s.id=(auth.jwt()->>'session_id')::uuid and s.user_id=auth.uid()
      and s.created_at > now()-interval '4 hours'
      and a.last_seen > now()-interval '15 minutes'
  );
$$;
revoke all on function private.admin_session_valid() from public;
grant execute on function private.admin_session_valid() to anon, authenticated;

create function public.touch_admin_session() returns boolean
language plpgsql security definer set search_path = '' as $$
declare sid uuid := (auth.jwt()->>'session_id')::uuid;
begin
  if auth.jwt()->>'aal' is distinct from 'aal2' or not exists (
    select 1 from auth.sessions where id=sid and user_id=auth.uid()
      and created_at > now()-interval '4 hours'
  ) then return false; end if;

  -- An expired row cannot be renewed. Only a fresh TOTP can initialize a new lease.
  update private.admin_activity set last_seen=now() where session_id=sid
    and last_seen > now()-interval '15 minutes';
  if found then return true; end if;
  if exists (select 1 from jsonb_array_elements(auth.jwt()->'amr') method
      where method->>'method'='totp' and to_timestamp((method->>'timestamp')::double precision)
        > now()-interval '5 minutes') then
    insert into private.admin_activity values(sid,now()) on conflict do nothing;
  end if;
  return private.admin_session_valid();
end $$;
revoke all on function public.touch_admin_session() from public, anon;
grant execute on function public.touch_admin_session() to authenticated;

create policy "Administrative membership needs MFA" on public.league_members
as restrictive for select to authenticated using ((select private.admin_session_valid()));

CREATE OR REPLACE FUNCTION private.add_league_admin(p_league_id uuid, p_email text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare target uuid;
begin
 if not private.admin_session_valid() then raise exception 'Verificá tu sesión de administración.' using errcode='42501'; end if;
 if (select auth.uid()) is null or not exists(select 1 from public.league_members where league_id=p_league_id and user_id=(select auth.uid()) and role='owner') then raise exception 'Solo el creador puede agregar administradores.' using errcode='42501'; end if;
 select id into target from auth.users where lower(email)=lower(trim(p_email)) and email_confirmed_at is not null;
 if target is null then raise exception 'Esa persona debe crear y confirmar su cuenta primero.'; end if;
 insert into public.league_members(league_id,user_id,role) values(p_league_id,target,'admin') on conflict(league_id,user_id) do nothing;
end $function$;

CREATE OR REPLACE FUNCTION private.create_league(p_request_id uuid, p_name text, p_slug text, p_mode text, p_purpose text, p_description text, p_expected integer, p_format text, p_primary text, p_secondary text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid := (select auth.uid()); lid uuid; sid uuid; did uuid; final_slug text;
begin
 if not private.admin_session_valid() then raise exception 'Verificá tu sesión de administración.' using errcode='42501'; end if;
 if u is null then raise exception 'Iniciá sesión para crear una liga.' using errcode='42501'; end if;
 if p_request_id is null then raise exception 'Falta el identificador de creación.'; end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text||p_request_id::text,0));
 select league_id into lid from private.league_creation_requests where user_id=u and request_id=p_request_id;
 if lid is not null then return (select jsonb_build_object('id',id,'slug',slug) from public.leagues where id=lid); end if;
 lid := gen_random_uuid(); final_slug := p_slug||'-'||substr(replace(lid::text,'-',''),1,8);
 insert into public.leagues(id,name,slug,mode,purpose,description,expected_participants,format,primary_color,secondary_color)
 values(lid,trim(p_name),final_slug,p_mode,p_purpose,trim(p_description),p_expected,p_format,p_primary,p_secondary);
 insert into public.league_members(league_id,user_id,role) values(lid,u,'owner');
 insert into public.seasons(league_id,name) values(lid,'Temporada 1') returning id into sid;
 insert into public.divisions(league_id,season_id,name) values(lid,sid,'Primera') returning id into did;
 insert into public.competitions(league_id,season_id,division_id,name,format) values(lid,sid,did,'Competencia principal',p_format);
 insert into private.league_creation_requests values(u,p_request_id,lid);
 return jsonb_build_object('id',lid,'slug',final_slug);
end $function$;

CREATE OR REPLACE FUNCTION private.is_league_admin(p_league uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select (select private.admin_session_valid()) and exists (
  select 1 from public.league_members where league_id=p_league and user_id=(select auth.uid())
 );
$function$;

CREATE OR REPLACE FUNCTION public.remove_league_admin(p_league_id uuid, p_email text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if not private.admin_session_valid() then raise exception 'Verificá tu sesión de administración.' using errcode='42501'; end if;
  if not exists (select 1 from public.league_members where league_id=p_league_id
    and user_id=auth.uid() and role='owner') then
    raise exception 'Solo el propietario puede quitar administradores.' using errcode='42501';
  end if;
  delete from public.league_members m using auth.users u
    where m.league_id=p_league_id and m.role='admin' and u.id=m.user_id
      and lower(u.email)=lower(trim(p_email));
  if not found then raise exception 'No hay un administrador con ese correo en esta liga.'; end if;
end $function$;

CREATE OR REPLACE FUNCTION public.set_league_visibility(p_league_id uuid, p_public boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if not private.admin_session_valid() then raise exception 'Verificá tu sesión de administración.' using errcode='42501'; end if;
  if p_public is null then raise exception 'Seleccioná la visibilidad.'; end if;
  if not exists (select 1 from public.league_members where league_id=p_league_id
    and user_id=auth.uid() and role='owner') then
    raise exception 'Solo el propietario puede cambiar la visibilidad.' using errcode='42501';
  end if;
  update public.leagues set is_public=p_public where id=p_league_id;
end $function$;
