-- Round 2, R8: business_profiles.whatsapp is empty by default, keeps a
-- 10-digit number and refuses anything else. Made-up login, rolled back.
-- Run as database owner.
begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  saved text;
  refused boolean;
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
    'whatsapp-fixture-' || owner_id || '@example.com', now(), now());
  insert into public.business_profiles (user_id, business_name, owner_name)
  values (owner_id, 'WhatsApp fixture', 'Owner');
  select whatsapp into saved from public.business_profiles where user_id = owner_id;
  if saved is distinct from '' then raise exception 'Expected an empty WhatsApp number, got %', saved; end if;

  update public.business_profiles set whatsapp = '9036426630' where user_id = owner_id;
  select whatsapp into saved from public.business_profiles where user_id = owner_id;
  if saved is distinct from '9036426630' then raise exception 'WhatsApp number not kept: %', saved; end if;

  refused := false;
  begin
    update public.business_profiles set whatsapp = '+91 90364' where user_id = owner_id;
  exception when check_violation then refused := true;
  end;
  if not refused then raise exception 'A wrong WhatsApp number was accepted'; end if;
  raise notice 'business whatsapp regressions passed';
end;
$$;
rollback;
