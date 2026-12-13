-- C8 (13 Dec 2026): super admin with email and password only. The admin area
-- needs its password step for this session; 5 wrong passwords lock it for 15
-- minutes; every try is logged; another session isn't let in; leaving closes
-- it. Made-up logins, rolled back. Run as database owner.
begin;
do $$
declare
  admin_id uuid := gen_random_uuid();
  owner_id uuid := gen_random_uuid();
  first_session uuid := gen_random_uuid();
  other_session uuid := gen_random_uuid();
  result jsonb;
  i integer;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                          created_at, updated_at)
  values (admin_id, '00000000-0000-0000-0000-000000000000', 'authenticated',
          'authenticated', 'admin-' || admin_id || '@example.com',
          extensions.crypt('Right-pass1', extensions.gen_salt('bf')), now(), now()),
         (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated',
          'authenticated', 'owner-' || owner_id || '@example.com',
          extensions.crypt('Owner-pass1', extensions.gen_salt('bf')), now(), now());
  insert into public.super_admins (user_id) values (admin_id);

  -- Not an admin: refused.
  perform set_config('request.jwt.claims', json_build_object('sub', owner_id,
    'aal', 'aal1', 'session_id', other_session)::text, true);
  set local role authenticated;
  begin
    perform public.admin_sign_in('Owner-pass1');
    raise exception 'A non-admin passed the admin password step';
  exception when insufficient_privilege then null;
  end;
  reset role;

  -- The admin with a password login only (aal1): not in yet.
  perform set_config('request.jwt.claims', json_build_object('sub', admin_id,
    'aal', 'aal1', 'session_id', first_session)::text, true);
  set local role authenticated;
  if public.is_super_admin() then raise exception 'In without the password step'; end if;
  result := public.admin_sign_in('wrong-1');
  if (result ->> 'ok')::boolean or (result ->> 'left')::int <> 4 then
    raise exception 'First wrong password: %', result;
  end if;
  for i in 2..4 loop
    result := public.admin_sign_in('wrong-' || i);
  end loop;
  if (result ->> 'left')::int <> 1 then raise exception 'Fourth: %', result; end if;
  result := public.admin_sign_in('wrong-5');
  if (result ->> 'locked_minutes')::int <> 15 then raise exception 'Fifth: %', result; end if;
  -- Locked: even the right password waits.
  result := public.admin_sign_in('Right-pass1');
  if (result ->> 'ok')::boolean or result ->> 'locked_minutes' is null then
    raise exception 'The lock let the right password in: %', result;
  end if;
  if public.is_super_admin() then raise exception 'In while locked'; end if;
  reset role;
  if (select count(*) from public.audit_log
      where actor_id = admin_id and action = 'admin_login_failed') <> 5 then
    raise exception 'Wrong passwords were not all logged';
  end if;

  -- 15 minutes later the right password opens the area for this session.
  update public.admin_login_failures set failed_at = failed_at - interval '16 minutes'
  where user_id = admin_id;
  set local role authenticated;
  result := public.admin_sign_in('Right-pass1', '{"browser": "Test", "password": "x"}');
  if not (result ->> 'ok')::boolean then raise exception 'Right password: %', result; end if;
  if not public.is_super_admin() then raise exception 'Not in after the password step'; end if;
  perform public.require_super_admin();
  -- A good login starts the count again.
  result := public.admin_sign_in('wrong-again');
  if (result ->> 'left')::int <> 4 then raise exception 'Count not restarted: %', result; end if;
  reset role;
  if exists (select 1 from public.audit_log where actor_id = admin_id
             and action = 'admin_login' and new_values ? 'password') then
    raise exception 'A password reached the audit log';
  end if;

  -- Another session of the same admin is not let in.
  perform set_config('request.jwt.claims', json_build_object('sub', admin_id,
    'aal', 'aal1', 'session_id', other_session)::text, true);
  set local role authenticated;
  if public.is_super_admin() then raise exception 'Another session was let in'; end if;
  reset role;

  -- Leaving closes it.
  perform set_config('request.jwt.claims', json_build_object('sub', admin_id,
    'aal', 'aal1', 'session_id', first_session)::text, true);
  set local role authenticated;
  perform public.admin_sign_out();
  if public.is_super_admin() then raise exception 'Still in after leaving'; end if;
  reset role;

  -- The old two-step login still counts.
  perform set_config('request.jwt.claims', json_build_object('sub', admin_id,
    'aal', 'aal2', 'session_id', other_session)::text, true);
  set local role authenticated;
  if not public.is_super_admin() then raise exception 'aal2 refused'; end if;
  reset role;
end $$;
select 'admin password login reached the end' as result;
rollback;
