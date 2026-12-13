-- C5 (13 Dec 2026): accountant invite and My clients. Invite links work once
-- and expire after 7 days, Resend replaces the link, nobody can read the
-- token, two owners give two companies, last opened is recorded, and Remove
-- ends access at once. Made-up logins, rolled back. Run as database owner.
begin;
do $$
declare
  owner_a uuid := gen_random_uuid();
  owner_b uuid := gen_random_uuid();
  accountant uuid := gen_random_uuid();
  email text := 'acc-' || gen_random_uuid() || '@example.com';
  access_a uuid;
  access_b uuid;
  first_link jsonb;
  link jsonb;
  result jsonb;
  shared integer;
  seen text;
  status text;
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  select id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'owner-' || id || '@example.com', now(), now()
  from unnest(array[owner_a, owner_b]) as id;
  insert into public.business_profiles (user_id, business_name, owner_name, gstin, city)
  values (owner_a, 'Client A', 'Owner A', '', 'Kochi'),
         (owner_b, 'Client B', 'Owner B', '', 'Mysuru');

  -- Two owners add the same accountant (with a mobile).
  perform set_config('request.jwt.claim.sub', owner_a::text, true);
  set local role authenticated;
  insert into public.business_access (accountant_email, accountant_mobile)
  values (email, '9876543210') returning id into access_a;
  first_link := public.accountant_invite_link(access_a);
  link := public.accountant_invite_link(access_a);
  if link ->> 'token' <> first_link ->> 'token' then
    raise exception 'The current link was not kept';
  end if;
  if link ->> 'business_name' <> 'Client A' or (link ->> 'has_account')::boolean then
    raise exception 'Wrong link details: %', link;
  end if;
  link := public.accountant_invite_link(access_a, true);  -- Resend
  if link ->> 'token' = first_link ->> 'token' then
    raise exception 'Resend kept the old link';
  end if;
  -- Nobody reads the token.
  begin
    perform invite_token from public.business_access where id = access_a;
    raise exception 'The token could be read';
  exception when insufficient_privilege then null;
  end;
  select case when has_account then 'joined' else 'invited' end into status
  from public.my_accountants() where id = access_a;
  if status <> 'invited' then raise exception 'Shown as %', status; end if;
  reset role;

  perform set_config('request.jwt.claim.sub', owner_b::text, true);
  set local role authenticated;
  insert into public.business_access (accountant_email) values (email)
  returning id into access_b;
  -- B can't make a link for A's accountant, or remove it.
  begin
    perform public.accountant_invite_link(access_a);
    raise exception 'Another owner made a link';
  exception when no_data_found then null;
  end;
  begin
    perform public.remove_accountant(access_a);
    raise exception 'Another owner removed an accountant';
  exception when no_data_found then null;
  end;
  perform public.accountant_invite_link(access_b);
  reset role;

  -- Opening links: the replaced one is unknown, the current one works once.
  result := public.accept_accountant_invite(first_link ->> 'token');
  if result ->> 'status' <> 'unknown' then raise exception 'Old link: %', result; end if;
  result := public.accept_accountant_invite(link ->> 'token');
  if result ->> 'status' <> 'ok' or result ->> 'email' <> email then
    raise exception 'Link not accepted: %', result;
  end if;
  result := public.accept_accountant_invite(link ->> 'token');
  if result ->> 'status' <> 'used' or result ->> 'business_name' <> 'Client A' then
    raise exception 'Used link: %', result;
  end if;
  -- An expired link says whose it was.
  update public.business_access set invite_expires_at = now() - interval '1 minute'
  where id = access_b;
  perform set_config('request.jwt.claim.sub', owner_b::text, true);
  set local role authenticated;
  link := public.accountant_invite_link(access_b);  -- expired: a new one
  reset role;
  update public.business_access set invite_expires_at = now() - interval '1 minute'
  where id = access_b;
  result := public.accept_accountant_invite(link ->> 'token');
  if result ->> 'status' <> 'expired' or result ->> 'business_name' <> 'Client B' then
    raise exception 'Expired link: %', result;
  end if;

  if public.auth_user_for_email(email) is not null then
    raise exception 'An account was found before sign-up';
  end if;

  -- The accountant (confirmed email) sees both companies.
  insert into auth.users (id, instance_id, aud, role, email, email_confirmed_at,
                          created_at, updated_at)
  values (accountant, '00000000-0000-0000-0000-000000000000', 'authenticated',
          'authenticated', email, now(), now(), now());
  if (public.auth_user_for_email(upper(email)) ->> 'has_password')::boolean then
    raise exception 'A new account was said to have a password';
  end if;
  perform set_config('request.jwt.claim.sub', accountant::text, true);
  set local role authenticated;
  select count(*) into shared from public.shared_businesses() s
  where s.invoices_this_month = 0 and s.last_invoice is null;
  if shared <> 2 then raise exception 'My clients shows % companies', shared; end if;
  select city into seen from public.shared_businesses() where business_name = 'Client A';
  if seen <> 'Kochi' then raise exception 'City: %', seen; end if;
  perform public.set_viewing_business(owner_a);
  if public.viewing_business() <> owner_a then raise exception 'Not viewing A'; end if;
  reset role;
  if (select last_opened_at from public.business_access where id = access_a) is null then
    raise exception 'Last opened not recorded';
  end if;

  -- Remove: gone at once.
  perform set_config('request.jwt.claim.sub', owner_a::text, true);
  set local role authenticated;
  if public.export_my_data()::text like '%invite_token%' then
    raise exception 'The data export carries an invite token';
  end if;
  if jsonb_array_length(public.export_my_data() -> 'accountant_access') <> 1 then
    raise exception 'The data export lost the accountant';
  end if;
  result := public.remove_accountant(access_a);
  if result ->> 'email' <> email or result ->> 'business_name' <> 'Client A' then
    raise exception 'Remove returned %', result;
  end if;
  reset role;
  perform set_config('request.jwt.claim.sub', accountant::text, true);
  set local role authenticated;
  if public.viewing_business() <> accountant then
    raise exception 'Still viewing a removed business';
  end if;
  select count(*) into shared from public.shared_businesses();
  if shared <> 1 then raise exception 'After remove: % companies', shared; end if;
  reset role;
end $$;
select 'accountant invites reached the end' as result;
rollback;
