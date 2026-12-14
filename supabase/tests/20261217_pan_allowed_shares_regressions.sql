-- Owner's answer of 14 Dec 2026: the super admin allows a shared PAN. Before
-- that a second account with the PAN is refused; after it, it is accepted
-- and the PAN is listed as allowed; stopping blocks new accounts again but
-- leaves the existing ones working. Only the admin may do it. Made-up
-- logins, rolled back. Run as database owner.
begin;
do $$
declare
  admin_id uuid := gen_random_uuid();
  first_id uuid := gen_random_uuid();
  second_id uuid := gen_random_uuid();
  third_id uuid := gen_random_uuid();
  the_pan constant text := 'ZZQPX9417K';
  refused boolean;
  listed jsonb;
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  select id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'panshare-' || id || '@example.com', now(), now()
  from unnest(array[admin_id, first_id, second_id, third_id]) id;
  insert into public.super_admins (user_id) values (admin_id);
  insert into public.business_profiles (user_id, business_name, owner_name, pan)
  values (first_id, 'Share One', 'Owner', the_pan);

  -- 1. Not allowed yet: a second account with the PAN is refused.
  refused := false;
  begin
    insert into public.business_profiles (user_id, business_name, owner_name, pan)
    values (second_id, 'Share Two', 'Owner', the_pan);
  exception when others then
    refused := sqlerrm like '%already used in a Simplek account%';
  end;
  if not refused then raise exception 'A second account took the PAN before it was allowed'; end if;

  -- 2. Only the super admin may allow it.
  perform set_config('request.jwt.claim.sub', first_id::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', first_id, 'aal', 'aal2')::text, true);
  refused := false;
  begin
    perform public.admin_allow_shared_pan(first_id, true, 'mine');
  exception when others then
    refused := true;
  end;
  if not refused then raise exception 'A business owner allowed a shared PAN'; end if;

  -- 3. The admin allows it: the second account is accepted, and it is listed as allowed.
  perform set_config('request.jwt.claim.sub', admin_id::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', admin_id, 'aal', 'aal2')::text, true);
  perform public.admin_allow_shared_pan(first_id, true, 'Owner''s own businesses');
  insert into public.business_profiles (user_id, business_name, owner_name, pan)
  values (second_id, 'Share Two', 'Owner', the_pan);
  select d into listed from jsonb_array_elements(public.admin_duplicate_pans()) d
  where d ->> 'pan' = 'ZZQPX****K';
  if listed is null or (listed ->> 'allowed')::boolean is not true
     or jsonb_array_length(listed -> 'businesses') <> 2 then
    raise exception 'The allowed PAN is not listed as allowed: %', listed;
  end if;
  if exists (select 1 from public.pan_allowed_shares where pan_hash = the_pan) then
    raise exception 'The PAN itself was stored';
  end if;
  if not exists (select 1 from public.audit_log where business_id = first_id
                 and action = 'setting_change' and entity = 'pan_share') then
    raise exception 'Allowing the PAN was not logged';
  end if;
  perform set_config('request.jwt.claim.sub', third_id::text, true);
  if not public.pan_available(the_pan) then
    raise exception 'pan_available says no for an allowed PAN';
  end if;

  -- 4. Stopping: a new account is refused again; the two keep working.
  perform set_config('request.jwt.claim.sub', admin_id::text, true);
  perform public.admin_allow_shared_pan(first_id, false, '');
  refused := false;
  begin
    insert into public.business_profiles (user_id, business_name, owner_name, pan)
    values (third_id, 'Share Three', 'Owner', the_pan);
  exception when others then
    refused := true;
  end;
  if not refused then raise exception 'A new account took the PAN after the permission was stopped'; end if;
  update public.business_profiles set business_name = 'Share Two Renamed' where user_id = second_id;
  if (select count(*) from public.business_profiles where pan = the_pan) <> 2 then
    raise exception 'The existing accounts lost the PAN';
  end if;

  raise notice 'pan_allowed_shares: all checks passed';
end;
$$;
rollback;
