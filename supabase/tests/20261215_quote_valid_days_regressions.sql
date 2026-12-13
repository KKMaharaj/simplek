-- Change request 13 Dec 2026, C3: a business's quotations are valid for 6
-- days unless the owner changes the default (1 to 365 days). Made-up login,
-- rolled back. Run as database owner.
begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  days integer;
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'quote-days-' || owner_id || '@example.com', now(), now());
  insert into public.business_profiles (user_id, business_name, owner_name)
  values (owner_id, 'Quote Traders', 'Quote Owner');

  select quote_valid_days into days from public.business_profiles where user_id = owner_id;
  if days is distinct from 6 then
    raise exception 'A new business should default to 6 days, is %', days;
  end if;

  -- The owner changes it through their own login.
  perform set_config('request.jwt.claim.sub', owner_id::text, true);
  set local role authenticated;
  update public.business_profiles set quote_valid_days = 10 where user_id = owner_id;
  select quote_valid_days into days from public.business_profiles where user_id = owner_id;
  if days is distinct from 10 then
    raise exception 'The owner should be able to change it to 10, is %', days;
  end if;

  begin
    update public.business_profiles set quote_valid_days = 0 where user_id = owner_id;
    raise exception 'A quotation valid for 0 days should be refused';
  exception when check_violation then
    null;
  end;
  reset role;
end $$;
select 'quote valid days reached the end' as result;
rollback;
