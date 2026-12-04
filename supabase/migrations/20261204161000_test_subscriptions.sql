-- The test checkout is available only in a separate Supabase environment.
-- These functions are callable only by the billing server's service role.
create table private.test_checkouts (
  account_id uuid primary key references auth.users(id) on delete cascade,
  reference uuid not null unique default gen_random_uuid(),
  amount numeric(12,2) not null check(amount>0),
  provider_id text unique,
  checkout_url text
);
revoke all on private.test_checkouts from public, anon, authenticated;
alter table private.test_checkouts enable row level security;

create function public.get_test_checkout(account uuid) returns jsonb
language sql stable security definer set search_path='' as $$
  select to_jsonb(t) from private.test_checkouts t where t.account_id=account;
$$;
revoke all on function public.get_test_checkout(uuid) from public,anon,authenticated;
grant execute on function public.get_test_checkout(uuid) to service_role;

create function public.reserve_test_checkout(account uuid, price numeric) returns jsonb
language plpgsql security definer set search_path='' as $$
declare row_data private.test_checkouts; fresh boolean;
begin
  insert into private.test_checkouts(account_id,amount) values(account,price) on conflict(account_id) do nothing;
  fresh:=found;
  select * into strict row_data from private.test_checkouts where account_id=account;
  return to_jsonb(row_data)||jsonb_build_object('fresh',fresh);
end $$;
create function public.release_rejected_test_checkout(ref uuid) returns void
language sql security definer set search_path='' as $$
  delete from private.test_checkouts where reference=ref and provider_id is null;
$$;
create function public.revoke_test_period(ref uuid,payment text) returns void
language sql security definer set search_path='' as $$
  update private.pro_periods p set revoked_at=now() from private.test_checkouts t
    where t.reference=ref and t.account_id=p.user_id and p.payment_reference='mp-test:'||payment and p.revoked_at is null;
$$;
revoke all on function public.release_rejected_test_checkout(uuid),public.revoke_test_period(uuid,text) from public,anon,authenticated;
grant execute on function public.release_rejected_test_checkout(uuid),public.revoke_test_period(uuid,text) to service_role;
create function public.link_test_checkout(ref uuid,subscription text,checkout text) returns void
language plpgsql security definer set search_path='' as $$
begin
  update private.test_checkouts set provider_id=subscription,checkout_url=checkout
    where reference=ref and (provider_id is null or provider_id=subscription);
  if not found then raise exception 'La referencia de prueba no coincide.'; end if;
end $$;
create function public.confirm_test_period(ref uuid,subscription text,payment text,paid_at timestamptz,paid_amount numeric) returns void
language plpgsql security definer set search_path='' as $$
declare account uuid;
begin
  select account_id into strict account from private.test_checkouts
    where reference=ref and provider_id=subscription and amount=paid_amount;
  insert into private.pro_periods(payment_reference,user_id,starts_at,ends_at)
  values('mp-test:'||payment,account,paid_at,paid_at+interval '1 month') on conflict(payment_reference) do nothing;
end $$;
revoke all on function public.reserve_test_checkout(uuid,numeric),public.link_test_checkout(uuid,text,text),
  public.confirm_test_period(uuid,text,text,timestamptz,numeric) from public,anon,authenticated;
grant execute on function public.reserve_test_checkout(uuid,numeric),public.link_test_checkout(uuid,text,text),
  public.confirm_test_period(uuid,text,text,timestamptz,numeric) to service_role;
