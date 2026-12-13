-- Change request 29 Nov 2026, pricing P1: Free is the first 50 invoices in
-- total and Unlimited is Rs 99 a month or Rs 999 a year; deleted invoices
-- still count and drafts don't; at the limit (only while the switch is on)
-- the message names the plan's own numbers. Made-up login, rolled back.
-- Run as database owner.
begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  free_limit integer;
  usage jsonb;
  message text;
begin
  select invoice_limit into free_limit from public.plans
  where code = 'free' and limit_period = 'lifetime' and price_monthly = 0;
  if free_limit is distinct from 50 then
    raise exception 'Free plan should be 50 invoices in total, is %', free_limit;
  end if;
  if not exists (select 1 from public.plans where code = 'unlimited'
                 and invoice_limit is null and price_monthly = 99 and price_yearly = 999) then
    raise exception 'Unlimited should be Rs 99 a month or Rs 999 a year';
  end if;

  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'price-owner-' || owner_id || '@example.com', now(), now());
  insert into public.business_profiles (user_id, business_name, owner_name)
  values (owner_id, 'Price Traders', 'Price Owner');

  -- 49 issued (one of them deleted) and a draft: 49 used, one left.
  insert into public.invoices (user_id, invoice_number, customer_name, invoice_date, status)
  select owner_id, 'PR/' || n, 'Customer', current_date, 'unpaid'
  from generate_series(1, 49) n;
  update public.invoices set deleted_at = now()
  where user_id = owner_id and invoice_number = 'PR/1';
  insert into public.invoices (user_id, invoice_number, customer_name, invoice_date, status)
  values (owner_id, 'PR/DRAFT', 'Customer', current_date, 'draft');

  usage := public.plan_usage(owner_id);
  if (usage ->> 'used')::int <> 49 or (usage ->> 'allowed')::int <> 50 then
    raise exception 'Usage wrong: %', usage;
  end if;

  update public.platform_settings set value = 'true' where key = 'enforce_plan_limits';
  perform public.check_invoice_limit(owner_id); -- 49 of 50: allowed

  insert into public.invoices (user_id, invoice_number, customer_name, invoice_date, status)
  values (owner_id, 'PR/50', 'Customer', current_date, 'unpaid');
  begin
    perform public.check_invoice_limit(owner_id);
    raise exception 'The 51st invoice was allowed';
  exception when sqlstate 'P0001' then
    get stacked diagnostics message = message_text;
  end;
  if message <> 'You''ve used your 50 free invoices. Upgrade to Unlimited: ₹99 a month or ₹999 a year.' then
    raise exception 'Limit message wrong: %', message;
  end if;

  if coalesce(public.platform_setting('support_contact') ->> 'email', '') = '' then
    raise exception 'Support email not set';
  end if;

  raise notice 'Pricing regressions passed';
end;
$$;
select 'pricing regressions reached the end' as result;
rollback;
