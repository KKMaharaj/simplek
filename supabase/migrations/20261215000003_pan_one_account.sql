-- C10 (change request 13 Dec 2026): one PAN = one Simplek account.
--
-- * PAN is kept upper-case and must look like AAAAA9999A. A GST business's
--   PAN is characters 3-12 of its GSTIN, so the two always match.
-- * A PAN already used by another account is refused with a clear message
--   (hint PAN_TAKEN), backed by a unique index.
-- * Businesses that already shared a PAN before today keep working: they
--   are marked pan_shared_before and listed in Admin for the owner to sort
--   out. Nothing is blocked automatically.
-- * Deleting an account doesn't reset the free invoices: a hash of the PAN
--   keeps the number used, and a new account with the same PAN carries on.
-- * Accountants don't need a PAN (they have no business profile).

-- 1. Tidy what is stored, then check the shape.
update public.business_profiles set pan = upper(btrim(pan)) where pan <> upper(btrim(pan));

alter table public.business_profiles
  add column if not exists pan_shared_before boolean not null default false;

update public.business_profiles p set pan_shared_before = true
where p.pan <> ''
  and exists (select 1 from public.business_profiles o
              where o.pan = p.pan and o.user_id <> p.user_id);

alter table public.business_profiles drop constraint if exists business_profiles_pan_format;
alter table public.business_profiles add constraint business_profiles_pan_format
  check (pan = '' or pan ~ '^[A-Z]{5}[0-9]{4}[A-Z]$');

create unique index if not exists business_profiles_one_account_per_pan
  on public.business_profiles (pan)
  where pan <> '' and not pan_shared_before;

-- 2. The PAN rules on every save.
create or replace function public.business_profile_pan_rules()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  new.pan := upper(btrim(coalesce(new.pan, '')));
  -- A GST business: the PAN comes from the GSTIN.
  if new.gst_registered and length(btrim(coalesce(new.gstin, ''))) = 15
     and upper(substr(btrim(new.gstin), 3, 10)) ~ '^[A-Z]{5}[0-9]{4}[A-Z]$' then
    new.pan := upper(substr(btrim(new.gstin), 3, 10));
  end if;
  if tg_op = 'UPDATE' and new.pan is distinct from old.pan then
    new.pan_shared_before := false;
  end if;
  if new.pan <> ''
     and (tg_op = 'INSERT' or new.pan is distinct from old.pan)
     and exists (select 1 from public.business_profiles o
                 where o.pan = new.pan and o.user_id <> new.user_id) then
    raise exception 'This PAN is already used in a Simplek account. To get back into that account, use Forgot password or contact us at support.simplek@gmail.com. Or enter a different PAN.'
      using errcode = '23505', hint = 'PAN_TAKEN';
  end if;
  return new;
end;
$$;

drop trigger if exists business_profile_pan_rules on public.business_profiles;
create trigger business_profile_pan_rules
  before insert or update of pan, gstin, gst_registered on public.business_profiles
  for each row execute function public.business_profile_pan_rules();

-- The app asks before saving, so the user sees the message at once.
create or replace function public.pan_available(p_pan text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select auth.uid() is not null
    and not exists (select 1 from public.business_profiles o
                    where o.pan = upper(btrim(coalesce(p_pan, '')))
                      and o.pan <> ''
                      and o.user_id <> auth.uid());
$$;
revoke all on function public.pan_available(text) from public, anon;
grant execute on function public.pan_available(text) to authenticated;

-- 3. Free invoices survive deleting the account: a one-way hash of the PAN
-- and the number used. No PAN or name is kept.
create table if not exists public.pan_invoice_usage (
  pan_hash text primary key,
  invoices_used integer not null default 0 check (invoices_used >= 0),
  updated_at timestamptz not null default now()
);
alter table public.pan_invoice_usage enable row level security;
revoke all on table public.pan_invoice_usage from anon, authenticated;

create or replace function public.pan_hash(p_pan text)
returns text
language sql
immutable
set search_path = public
as $$
  select case when coalesce(btrim(p_pan), '') = '' then null
    else encode(sha256(convert_to('simplek-pan:' || upper(btrim(p_pan)), 'UTF8')), 'hex') end;
$$;
revoke all on function public.pan_hash(text) from public, anon, authenticated;

-- Invoices used before by deleted accounts with this business's PAN.
create or replace function public.carried_invoices(p_business uuid)
returns integer
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((select u.invoices_used
                   from public.business_profiles p
                   join public.pan_invoice_usage u on u.pan_hash = public.pan_hash(p.pan)
                   where p.user_id = p_business and p.pan <> ''), 0);
$$;
revoke all on function public.carried_invoices(uuid) from public, anon, authenticated;

-- plan_usage: as before, plus the carried invoices on a lifetime limit.
create or replace function public.plan_usage(p_business uuid)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  with current_plan as (
    select bp.starts_on, bp.ends_on, bp.extra_invoices, pl.*
    from public.business_plans bp
    join public.plans pl on pl.id = bp.plan_id
    where bp.business_id = p_business
      and bp.starts_on <= current_date
      and (bp.ends_on is null or bp.ends_on >= current_date)
    order by bp.starts_on desc, bp.changed_at desc
    limit 1
  ), effective as (
    select * from current_plan
    union all
    select null::date, null::date, 0, pl.*
    from public.plans pl
    where pl.code = 'free' and not exists (select 1 from current_plan)
  ), used as (
    select count(*) as n
    from public.invoices i, effective e
    where i.user_id = p_business
      and i.status <> 'draft'
      and (e.limit_period <> 'monthly'
           or date_trunc('month', i.created_at at time zone 'Asia/Kolkata')
              = date_trunc('month', now() at time zone 'Asia/Kolkata'))
  )
  select jsonb_build_object(
    'plan_id', e.id,
    'plan_code', e.code,
    'plan_name', e.name,
    'invoice_limit', e.invoice_limit,
    'limit_period', e.limit_period,
    'extra_invoices', e.extra_invoices,
    'allowed', case when e.invoice_limit is null or e.limit_period = 'none' then null
                    else e.invoice_limit + e.extra_invoices end,
    'used', u.n + case when e.limit_period = 'lifetime'
                       then public.carried_invoices(p_business) else 0 end,
    'carried', case when e.limit_period = 'lifetime'
                    then public.carried_invoices(p_business) else 0 end,
    'starts_on', e.starts_on,
    'ends_on', e.ends_on,
    'price_monthly', e.price_monthly,
    'price_yearly', e.price_yearly,
    'enforced', coalesce((public.platform_setting('enforce_plan_limits'))::boolean, false)
  )
  from effective e, used u
  limit 1;
$$;
revoke all on function public.plan_usage(uuid) from public, anon, authenticated;

-- Before an account's rows go, remember its PAN's invoices (its own and any
-- it carried), keeping the larger count if the PAN was seen before.
create or replace function public.remember_pan_usage(p_user uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  hashed text;
  used integer;
begin
  select public.pan_hash(p.pan) into hashed
  from public.business_profiles p where p.user_id = p_user;
  if hashed is null then return; end if;
  select count(*) + public.carried_invoices(p_user) into used
  from public.invoices i where i.user_id = p_user and i.status <> 'draft';
  insert into public.pan_invoice_usage (pan_hash, invoices_used, updated_at)
  values (hashed, used, now())
  on conflict (pan_hash) do update
    set invoices_used = greatest(public.pan_invoice_usage.invoices_used, excluded.invoices_used),
        updated_at = now();
end;
$$;
revoke all on function public.remember_pan_usage(uuid) from public, anon, authenticated;

-- purge_account: as before, with remember_pan_usage first.
create or replace function public.purge_account(p_user uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  email text;
begin
  perform public.remember_pan_usage(p_user);
  select u.email into email from auth.users u where u.id = p_user;
  delete from public.payments where invoice_id in
    (select id from public.invoices where user_id = p_user);
  delete from public.invoice_items where invoice_id in
    (select id from public.invoices where user_id = p_user);
  -- Quotations point at invoices they were converted to.
  delete from public.quotation_items where quotation_id in
    (select id from public.quotations where user_id = p_user);
  delete from public.quotations where user_id = p_user;
  delete from public.invoices where user_id = p_user;
  delete from public.customers where user_id = p_user;
  delete from public.products where user_id = p_user;
  delete from public.business_document_counters where user_id = p_user;
  delete from public.business_viewing where user_id = p_user or owner_id = p_user;
  delete from public.business_access where owner_id = p_user
    or (email is not null and accountant_email = lower(email));
  delete from public.business_profiles where user_id = p_user;
  delete from public.privacy_nominees where user_id = p_user;
  delete from public.privacy_requests where user_id = p_user;
  delete from public.consents where user_id = p_user;
  -- Security log entries stay for a year, then privacy_cleanup anonymises them.
  update public.audit_log set subject_deleted_at = now()
    where (business_id = p_user or actor_id = p_user) and subject_deleted_at is null;
  update public.account_deletions set completed_at = now() where user_id = p_user;
  delete from auth.users where id = p_user;
end;
$$;

-- 4. Admin: PAN is personal data, so it is masked (ABCDE****F), and the
-- PANs used by more than one account are listed for the owner.
create or replace function public.mask_pan(p_pan text)
returns text
language sql
immutable
as $$
  select case when coalesce(p_pan, '') = '' then ''
    else left(p_pan, 5) || '****' || right(p_pan, 1) end;
$$;

create or replace function public.admin_duplicate_pans()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  perform public.require_super_admin();
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'pan', public.mask_pan(d.pan),
      'businesses', d.businesses) order by d.pan)
    from (
      select p.pan, jsonb_agg(jsonb_build_object(
          'user_id', p.user_id, 'business_name', p.business_name,
          'email', lower(u.email), 'joined', u.created_at)
          order by u.created_at) as businesses
      from public.business_profiles p
      left join auth.users u on u.id = p.user_id
      where p.pan <> ''
      group by p.pan
      having count(*) > 1
    ) d), '[]'::jsonb);
end;
$$;
revoke all on function public.admin_duplicate_pans() from public, anon;
grant execute on function public.admin_duplicate_pans() to authenticated;

-- admin_business: as before, with the PAN masked.
create or replace function public.admin_business(p_business uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  result jsonb;
begin
  perform public.require_super_admin();
  select jsonb_build_object(
    'row', (select to_jsonb(r) from public.admin_business_rows() r where r.user_id = p_business),
    'profile', (select to_jsonb(p) - 'bank_account' - 'pan' || jsonb_build_object(
        'pan', public.mask_pan(p.pan),
        'bank_account_last4', right(p.bank_account, 4))
      from public.business_profiles p where p.user_id = p_business),
    'account', (select jsonb_build_object('email', lower(u.email), 'phone', u.phone,
        'name', u.raw_user_meta_data ->> 'full_name', 'mobile', u.raw_user_meta_data ->> 'mobile',
        'joined', u.created_at, 'last_login', u.last_sign_in_at,
        'email_confirmed', u.email_confirmed_at is not null)
      from auth.users u where u.id = p_business),
    'totals', jsonb_build_object(
      'invoices', (select count(*) from public.invoices where user_id = p_business),
      'deleted_invoices', (select count(*) from public.invoices
                           where user_id = p_business and deleted_at is not null),
      'customers', (select count(*) from public.customers where user_id = p_business),
      'items', (select count(*) from public.products where user_id = p_business)),
    'usage_by_month', (select jsonb_agg(jsonb_build_object('month', to_char(m, 'YYYY-MM'),
        'count', (select count(*) from public.invoices i where i.user_id = p_business
                  and i.status <> 'draft'
                  and date_trunc('month', i.created_at at time zone 'Asia/Kolkata') = m)) order by m)
      from (select date_trunc('month', (now() at time zone 'Asia/Kolkata')) - make_interval(months => g) m
            from generate_series(11, 0, -1) g) months),
    'people', coalesce((select jsonb_agg(jsonb_build_object('email', a.accountant_email,
        'given', a.created_at) order by a.created_at)
      from public.business_access a where a.owner_id = p_business), '[]'),
    'plan', public.plan_usage(p_business),
    'plan_history', coalesce((select jsonb_agg(jsonb_build_object('plan', pl.name,
        'starts_on', bp.starts_on, 'ends_on', bp.ends_on, 'extra_invoices', bp.extra_invoices,
        'reason', bp.reason, 'changed_at', bp.changed_at,
        'changed_by', (select lower(email) from auth.users where id = bp.changed_by))
        order by bp.changed_at desc)
      from public.business_plans bp join public.plans pl on pl.id = bp.plan_id
      where bp.business_id = p_business), '[]'),
    'notes', coalesce((select jsonb_agg(jsonb_build_object('note', n.note, 'created_at', n.created_at,
        'by', (select lower(email) from auth.users where id = n.created_by)) order by n.created_at desc)
      from public.admin_notes n where n.business_id = p_business), '[]'),
    'suspended', exists (select 1 from public.account_flags
                         where user_id = p_business and suspended_at is not null),
    'deletion_due', (select scheduled_for from public.account_deletions
                     where user_id = p_business and cancelled_at is null and completed_at is null)
  ) into result;
  if result -> 'row' is null or result -> 'row' = 'null'::jsonb then
    raise exception 'Business not found';
  end if;
  return result;
end;
$$;

