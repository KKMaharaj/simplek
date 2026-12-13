-- Change request 29 Nov 2026, pricing P1 (confirmed in the 13 Dec list):
-- Free = the first 50 invoices in total (deleted ones still count, drafts
-- don't); Unlimited = Rs 99 a month or Rs 999 a year. Replaces the 250 /
-- Rs 250 / Rs 1,500 of 20261127000006, which is already applied, so this is
-- a new migration. "enforce_plan_limits" is left as it is (off).
begin;

update public.plans
set invoice_limit = 50, limit_period = 'lifetime',
    price_monthly = 0, price_yearly = 0, updated_at = now()
where code = 'free';

update public.plans
set invoice_limit = null, limit_period = 'none',
    price_monthly = 99, price_yearly = 999, updated_at = now()
where code = 'unlimited';

-- The limit message names the plan's own numbers, so it never goes stale:
-- "You've used your 50 free invoices. Upgrade to Unlimited: ₹99 a month or
-- ₹999 a year."
create or replace function public.check_invoice_limit(p_user uuid)
returns void
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  usage jsonb := public.plan_usage(p_user);
  paid record;
  upgrade text := '';
begin
  if (usage ->> 'enforced')::boolean
     and usage ->> 'allowed' is not null
     and (usage ->> 'used')::int >= (usage ->> 'allowed')::int then
    select price_monthly, price_yearly into paid
    from public.plans where code = 'unlimited' and active;
    if found then
      -- 99.00 -> "99", 99.50 -> "99.5".
      upgrade := format(' Upgrade to Unlimited: ₹%s a month or ₹%s a year.',
        rtrim(rtrim(paid.price_monthly::text, '0'), '.'),
        rtrim(rtrim(paid.price_yearly::text, '0'), '.'));
    end if;
    if usage ->> 'plan_code' = 'free' then
      raise exception 'You''ve used your % free invoices.%', usage ->> 'allowed', upgrade
        using errcode = 'P0001', hint = 'PLAN_LIMIT';
    end if;
    raise exception 'You''ve used all % invoices in your plan.%', usage ->> 'allowed', upgrade
      using errcode = 'P0001', hint = 'PLAN_LIMIT';
  end if;
end;
$$;
revoke all on function public.check_invoice_limit(uuid) from public, anon;
grant execute on function public.check_invoice_limit(uuid) to authenticated;

-- P4: the support email, where none is set yet.
update public.platform_settings
set value = jsonb_set(value, '{email}', '"support.simplek@gmail.com"'), updated_at = now()
where key = 'support_contact'
  and coalesce(value ->> 'email', '') = '';

commit;
