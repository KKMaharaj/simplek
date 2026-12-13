-- C6 (13 Dec 2026): "Set up later". An account without a business profile
-- can add customers and items, and the 30-day clean-up keeps it once it has
-- anything; an untouched sign-up is still removed. Made-up logins, rolled
-- back. Run as database owner.
begin;
do $$
declare
  used_id uuid := gen_random_uuid();
  idle_id uuid := gen_random_uuid();
  removed uuid[];
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (used_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'later-used-' || used_id || '@example.com', now() - interval '40 days', now()),
         (idle_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'later-idle-' || idle_id || '@example.com', now() - interval '40 days', now());

  perform set_config('request.jwt.claim.sub', used_id::text, true);
  set local role authenticated;
  insert into public.customers (user_id, name) values (used_id, 'Later Customer');
  insert into public.products (user_id, name, product_type, gst_rate, selling_price, is_active)
  values (used_id, 'Later Item', 'service', 0, 100, true);
  reset role;

  select array_agg(c.cleaned) into removed from public.privacy_cleanup(now()) as c(cleaned);
  if used_id = any(coalesce(removed, '{}')) then
    raise exception 'An account in use was cleaned up';
  end if;
  if not (idle_id = any(coalesce(removed, '{}'))) then
    raise exception 'An untouched sign-up was kept';
  end if;
end $$;
select 'set up later reached the end' as result;
rollback;
