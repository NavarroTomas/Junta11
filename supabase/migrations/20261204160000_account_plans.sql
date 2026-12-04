-- Entitlements belong to the organizer. Only a trusted billing process may
-- write paid periods. Ending a period never removes league data or membership.
create table private.pro_periods (
  payment_reference text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  starts_at timestamptz not null,
  ends_at timestamptz not null check (ends_at > starts_at),
  revoked_at timestamptz
);
create index pro_periods_account on private.pro_periods(user_id, ends_at);
revoke all on private.pro_periods from public, anon, authenticated;
alter table private.pro_periods enable row level security;

create function private.owned_league_limit(account_id uuid) returns integer
language sql stable set search_path = '' as $$
  select case when exists (
    select from private.pro_periods where user_id = account_id
    and starts_at <= now() and ends_at > now() and revoked_at is null
  ) then 5 else 1 end;
$$;
revoke all on function private.owned_league_limit(uuid) from public, anon, authenticated;

create function public.my_account_plan() returns jsonb
language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('league_limit',private.owned_league_limit(auth.uid()),
    'owned_leagues',count(*)) from public.league_members
  where user_id = (select auth.uid()) and role = 'owner';
$$;
revoke all on function public.my_account_plan() from public, anon;
grant execute on function public.my_account_plan() to authenticated;

-- All existing creation clients insert the owner within the same transaction.
-- AFTER INSERT also respects ON CONFLICT DO NOTHING and rolls back the league
-- together with the membership if two different requests compete for the last slot.
create function private.check_owner_limit() returns trigger
language plpgsql security definer set search_path = '' as $$
declare allowed integer;
begin
  if new.role <> 'owner' then return null; end if;
  if tg_op = 'UPDATE' then
    if old.role = 'owner' and old.user_id = new.user_id then return null; end if;
  end if;
  perform pg_advisory_xact_lock(hashtextextended('junta11:owner:' || new.user_id::text,0));
  allowed := private.owned_league_limit(new.user_id);
  if (select count(*) from public.league_members where user_id=new.user_id and role='owner') > allowed then
    raise exception 'Alcanzaste el límite de % liga(s) propia(s) de tu plan.', allowed;
  end if;
  return null;
end $$;
revoke all on function private.check_owner_limit() from public, anon, authenticated;
create trigger check_owner_limit after insert or update of role,user_id on public.league_members
for each row execute function private.check_owner_limit();

create function public.schedule_matchday(p_competition uuid,p_round integer,
  p_matches uuid[],p_start timestamptz,p_minutes integer,p_venue text) returns integer
language plpgsql security invoker set search_path = '' as $$
declare league uuid; expected uuid[]; changed integer;
begin
  select c.league_id into strict league from public.competitions c where c.id=p_competition for update;
  if not private.is_league_admin(league) then raise exception 'Se requiere acceso administrativo.' using errcode='42501'; end if;
  if not private.league_has_pro(league) then raise exception 'La programación por jornada requiere Junta11 Pro.'; end if;
  if p_start is null or p_minutes is null or p_minutes not between 1 and 480 or
      nullif(trim(p_venue),'') is null or length(trim(p_venue)) > 160 then
    raise exception 'Revisá el horario, la duración y la cancha.';
  end if;
  select array_agg(id order by id) into expected from (
    select id from public.matches where competition_id=p_competition and league_id=league
      and round=p_round and status='scheduled' and starts_at is null order by id for update
  ) pending;
  if expected is null or expected is distinct from p_matches then
    raise exception 'La jornada cambió. Actualizá la vista previa.';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(league::text || ':' || lower(trim(p_venue)),0));
  if exists (select from public.matches m where m.league_id=league
    and lower(trim(m.venue))=lower(trim(p_venue))
    and m.starts_at > p_start-make_interval(mins=>p_minutes)
    and m.starts_at < p_start+cardinality(expected)*make_interval(mins=>p_minutes)) then
    raise exception 'Ya hay un partido en esa cancha durante los turnos elegidos.';
  end if;
  update public.matches m set starts_at=p_start+(item.position-1)*make_interval(mins=>p_minutes),
    venue=trim(p_venue) from unnest(expected) with ordinality item(id,position)
    where m.id=item.id and m.league_id=league and m.competition_id=p_competition;
  get diagnostics changed = row_count;
  if changed <> cardinality(expected) then raise exception 'No se pudo guardar la jornada completa.'; end if;
  return changed;
end $$;
create function private.league_has_pro(league uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.is_league_admin(league) and exists (
    select from public.league_members m where m.league_id=league and m.role='owner'
    and private.owned_league_limit(m.user_id)=5
  );
$$;
revoke all on function private.league_has_pro(uuid), public.schedule_matchday(uuid,integer,uuid[],timestamptz,integer,text) from public,anon;
grant execute on function private.league_has_pro(uuid), public.schedule_matchday(uuid,integer,uuid[],timestamptz,integer,text) to authenticated;
