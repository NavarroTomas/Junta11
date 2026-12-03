-- Minimal league model. The local stack supplies real Auth, JWT verification and PostgREST.
create schema private;
grant usage on schema private to authenticated;
create table public.league_members (
  league_id uuid not null,
  user_id uuid not null references auth.users,
  role text not null check(role in ('owner','admin')),
  primary key (league_id,user_id)
);
alter table public.league_members enable row level security;
grant select on public.league_members to authenticated;
create policy own_membership on public.league_members for select to authenticated using (user_id=auth.uid());
