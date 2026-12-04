alter table public.leagues
  add column banner_url text,
  add column home_section text not null default 'Inicio'
    check (home_section in ('Inicio','Partidos','Noticias'));
grant update (banner_url, home_section) on public.leagues to authenticated;

create policy "Read published league banners" on storage.objects for select
using (bucket_id = 'league-images' and exists (
  select 1 from public.leagues l where l.is_public
    and l.id::text = split_part(storage.objects.name,'/',1)
    and split_part(l.banner_url,'/storage/v1/object/authenticated/league-images/',2) = storage.objects.name
));

-- The account directory only returns the signed-in member's card fields.
create function private.my_league_cards()
returns table (id uuid, name text, slug text, mode text, logo_url text, description text)
language sql stable security definer set search_path = '' as $$
  select l.id,l.name,l.slug,l.mode,l.logo_url,l.description
  from public.league_members m join public.leagues l on l.id=m.league_id
  where m.user_id=(select auth.uid()) order by l.name,l.id
$$;
create function public.my_league_cards()
returns table (id uuid, name text, slug text, mode text, logo_url text, description text)
language sql stable security invoker set search_path = '' as $$
  select * from private.my_league_cards()
$$;
revoke all on function private.my_league_cards(), public.my_league_cards() from public,anon;
grant execute on function private.my_league_cards(), public.my_league_cards() to authenticated;

create function private.complete_competition_fixture(p_league_id uuid,p_competition_id uuid)
returns integer language plpgsql security definer set search_path = '' as $$
declare
  fmt text; roster uuid[]; n integer; h uuid; a uuid; swap uuid;
  jornada integer; added integer := 0;
begin
  if not private.is_league_admin(p_league_id) then
    raise exception 'Se requiere administración verificada.' using errcode='42501';
  end if;
  -- Coordinate with the initial-fixture RPC used by earlier clients.
  perform pg_advisory_xact_lock(hashtextextended(p_league_id::text,0));
  select c.format into strict fmt from public.competitions c
    join public.leagues l on l.id=c.league_id
    join public.divisions d on d.id=c.division_id and d.season_id=c.season_id and d.league_id=c.league_id
    where c.id=p_competition_id and c.league_id=p_league_id and l.mode='teams'
    for update of c;
  if fmt not in ('round_robin','double_round_robin') then raise exception 'Elegí una competencia de liga.'; end if;
  select array_agg(id order by id) into roster from public.teams where league_id=p_league_id and is_active;
  n := coalesce(cardinality(roster),0);
  if n not between 2 and 128 then raise exception 'Cargá entre 2 y 128 equipos activos.'; end if;
  if n % 2 = 1 then roster := array_append(roster,null::uuid); n := n+1; end if;
  for leg in 1..(case when fmt='double_round_robin' then 2 else 1 end) loop
    for r in 1..n-1 loop
      for i in 1..n/2 loop
        h := roster[i]; a := roster[n+1-i];
        if h is null or a is null then continue; end if;
        if (leg=2) <> (r%2=0) then swap:=h; h:=a; a:=swap; end if;
        if exists(select from public.matches where competition_id=p_competition_id
          and ((home_team_id=h and away_team_id=a) or (fmt='round_robin' and home_team_id=a and away_team_id=h))) then continue; end if;
        jornada := (leg-1)*(n-1)+r;
        while exists(select from public.matches where competition_id=p_competition_id and round=jornada
          and (home_team_id in (h,a) or away_team_id in (h,a))) loop jornada:=jornada+1; end loop;
        insert into public.matches(league_id,competition_id,round,home_team_id,away_team_id)
          values(p_league_id,p_competition_id,jornada,h,a);
        added:=added+1;
      end loop;
      roster := roster[1:1] || roster[n:n] || roster[2:n-1];
    end loop;
  end loop;
  return added;
end $$;
create function public.complete_competition_fixture(p_league_id uuid,p_competition_id uuid)
returns integer language sql security invoker set search_path = '' as $$
  select private.complete_competition_fixture(p_league_id,p_competition_id)
$$;
revoke all on function private.complete_competition_fixture(uuid,uuid), public.complete_competition_fixture(uuid,uuid) from public,anon;
grant execute on function private.complete_competition_fixture(uuid,uuid), public.complete_competition_fixture(uuid,uuid) to authenticated;
