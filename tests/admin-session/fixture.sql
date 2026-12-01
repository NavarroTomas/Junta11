-- Run after tests/league-privacy/fixture.sql in a disposable database only.
create schema private;
grant usage on schema private to authenticated,anon;
create table auth.sessions(id uuid primary key,user_id uuid,created_at timestamptz);
create function auth.jwt() returns jsonb language sql stable as $$
  select current_setting('request.jwt.claims',true)::jsonb
$$;
insert into auth.sessions values (
  '00000000-0000-4000-a000-000000000099',
  '00000000-0000-4000-a000-000000000011',now()
);
