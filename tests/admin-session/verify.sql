set role authenticated;
set request.jwt.claim.sub='00000000-0000-4000-a000-000000000011';
select set_config('request.jwt.claims',jsonb_build_object('session_id','00000000-0000-4000-a000-000000000099','aal','aal1')::text,false);
do $$ begin
 if public.touch_admin_session() or private.admin_session_valid() or exists(select from public.league_members) then
   raise exception 'Una contraseña abrió el panel'; end if;
 begin
   perform public.set_league_visibility('00000000-0000-4000-a000-000000000001',true);
   raise exception 'Se permitió cambiar visibilidad con un factor';
 exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claims', (auth.jwt() || jsonb_build_object('aal','aal2','amr',
  jsonb_build_array(jsonb_build_object('method','totp','timestamp',extract(epoch from now())))))::text,false);
do $$ begin
 if not public.touch_admin_session() then raise exception 'No se abrió la sesión MFA'; end if;
 if not private.is_league_admin('00000000-0000-4000-a000-000000000001') then
   raise exception 'No se habilitó el propietario verificado'; end if;
 if private.is_league_admin('00000000-0000-4000-a000-000000000002') then raise exception 'Acceso cruzado'; end if;
end $$;
reset role;
update private.admin_activity set last_seen=now()-interval '15 minutes';
set role authenticated;
do $$ begin
 if public.touch_admin_session() or private.admin_session_valid() then raise exception 'Se reactivó una sesión inactiva'; end if;
end $$;
reset role;
update private.admin_activity set last_seen=now();
update auth.sessions set created_at=now()-interval '4 hours';
set role authenticated;
do $$ begin
 if public.touch_admin_session() or private.admin_session_valid() then raise exception 'Se superó el límite absoluto'; end if;
end $$;
reset role;
delete from auth.sessions;
set role authenticated;
do $$ begin
 if public.touch_admin_session() or private.admin_session_valid() then raise exception 'Sesión revocada aceptada'; end if;
end $$;
reset role;
