-- Run in an empty, disposable PostgreSQL database with psql -v ON_ERROR_STOP=1.
begin;
create role anon;
create role authenticated;
create role service_role;
create schema private;
create schema auth;
create table auth.users(id uuid primary key);
create function auth.uid() returns uuid language sql as
$$ select current_setting('test.account')::uuid $$;
create table public.league_members(league_id uuid,user_id uuid,role text,primary key(league_id,user_id));
create table public.competitions(id uuid primary key,league_id uuid);
create table public.matches(id uuid primary key,league_id uuid,competition_id uuid,round integer,status text,starts_at timestamptz,venue text);
create function private.is_league_admin(uuid) returns boolean language sql as
$$ select current_setting('test.admin')='yes' $$;
grant usage on schema private to authenticated;
grant select,update on public.competitions, public.matches to authenticated;
\ir ../supabase/migrations/20261204160000_account_plans.sql
\ir ../supabase/migrations/20261204161000_test_subscriptions.sql
set test.account='00000000-0000-0000-0000-000000000001';
set test.admin='yes';
insert into auth.users values(auth.uid());
do $$
declare owner_id uuid:=auth.uid(); lid uuid:=gen_random_uuid(); cid uuid:=gen_random_uuid();
  ids uuid[]; prior uuid:=gen_random_uuid(); saved timestamptz:='2027-01-02 10:00Z';
begin
  insert into public.league_members values(lid,owner_id,'owner'),(gen_random_uuid(),owner_id,'admin');
  if public.my_account_plan() <> '{"league_limit":1,"owned_leagues":1}'::jsonb then raise exception 'Free count'; end if;
  begin
    insert into public.league_members values(gen_random_uuid(),owner_id,'owner');
    raise exception 'Free quota failure';
  exception when raise_exception then if sqlerrm not like 'Alcanzaste%' then raise; end if; end;
  insert into private.pro_periods values('test-only',owner_id,now()-interval '1 day',now()+interval '1 month',null);
  for i in 1..4 loop insert into public.league_members values(gen_random_uuid(),owner_id,'owner'); end loop;
  if public.my_account_plan() <> '{"league_limit":5,"owned_leagues":5}'::jsonb then raise exception 'Pro count'; end if;
  begin
    insert into public.league_members values(gen_random_uuid(),owner_id,'owner');
    raise exception 'Pro quota failure';
  exception when raise_exception then if sqlerrm not like 'Alcanzaste%' then raise; end if; end;
  insert into public.competitions values(cid,lid);
  insert into public.matches values(prior,lid,cid,1,'scheduled',saved,'Cancha A');
  insert into public.matches select gen_random_uuid(),lid,cid,1,'scheduled',null,'' from generate_series(1,2);
  select array_agg(id order by id) into ids from public.matches where starts_at is null;
  set local role authenticated;
  if has_table_privilege('authenticated','private.pro_periods','insert') then raise exception 'Client can grant Pro'; end if;
  begin
    perform public.schedule_matchday(cid,1,ids,saved,60,'Cancha A');
    raise exception 'Collision allowed';
  exception when raise_exception then if sqlerrm not like 'Ya hay%' then raise; end if; end;
  if public.schedule_matchday(cid,1,ids,saved+interval '1 day',60,'Cancha A') <> 2 then raise exception 'Batch count'; end if;
  if (select starts_at from public.matches where id=prior) <> saved then raise exception 'Existing match changed'; end if;
  if (select starts_at from public.matches where id=ids[2]) <> saved+interval '25 hours' then raise exception 'Incorrect interval'; end if;
  begin
    perform public.schedule_matchday(cid,1,ids,saved,60,'Cancha B');
    raise exception 'Stale preview accepted';
  exception when raise_exception then if sqlerrm not like 'La jornada cambió%' then raise; end if; end;
  reset role;
  update private.pro_periods set ends_at=now()-interval '1 hour';
  if public.my_account_plan() <> '{"league_limit":1,"owned_leagues":5}'::jsonb then raise exception 'Expiry lost leagues'; end if;
  begin
    perform public.schedule_matchday(cid,1,ids,saved,60,'Cancha A');
    raise exception 'Expired account scheduled matches';
  exception when raise_exception then if sqlerrm not like 'La programación%' then raise; end if; end;
end $$;
do $$
declare ref uuid; reservation jsonb;
begin
  if has_function_privilege('authenticated','public.confirm_test_period(uuid,text,text,timestamptz,numeric)','execute')
  then raise exception 'Client can confirm payments'; end if;
  reservation:=public.reserve_test_checkout(auth.uid(),1000);
  ref:=(reservation->>'reference')::uuid;
  if not (reservation->>'fresh')::boolean then raise exception 'Missing reservation'; end if;
  if (public.reserve_test_checkout(auth.uid(),1000)->>'fresh')::boolean then raise exception 'Duplicate checkout'; end if;
  perform public.link_test_checkout(ref,'sub-test','https://www.mercadopago.com.ar/');
  perform public.confirm_test_period(ref,'sub-test','sample',now(),1000);
  perform public.confirm_test_period(ref,'sub-test','sample',now(),1000);
  if public.my_account_plan()->>'league_limit' <> '5' or
    (select count(*) from private.pro_periods where payment_reference='mp-test:sample')<>1 then raise exception 'Payment replay'; end if;
  begin
    perform public.confirm_test_period(ref,'sub-test','wrong-price',now(),1);
    raise exception 'Price mismatch accepted';
  exception when no_data_found then null; end;
end $$;
rollback;
