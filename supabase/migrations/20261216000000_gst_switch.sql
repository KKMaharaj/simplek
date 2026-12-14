-- Part G (change request 29 Nov 2026): "My business is now registered
-- under GST".
-- * Every invoice and quotation remembers whether it was made as a GST
--   document (invoices.is_tax_invoice, quotations.is_gst_quotation). Existing
--   ones are filled from the business's current setting (or tax on the
--   document), so nothing that prints today changes. New ones take the
--   business's setting when they are first saved; the flag never changes
--   afterwards, so a switch to GST never turns old plain invoices into tax
--   invoices.
-- * switch_to_gst(): the owner's switch, with the GSTIN checked (format and
--   check digit), the registration type and date, and an audit entry.
-- * Switching back is not in the app: the owner can't turn GST off by
--   saving the profile; the super admin can (admin_set_gst_registered),
--   logged, and the invoice flags still never change.
-- * Reports: the GSTR-1 figures and checks count tax invoices only, and the
--   Tally export says per invoice whether it is a tax invoice.
begin;

-- 1. The flag on every document --------------------------------------------

alter table public.invoices add column if not exists is_tax_invoice boolean;
alter table public.quotations add column if not exists is_gst_quotation boolean;

update public.invoices i
set is_tax_invoice =
  coalesce((select p.gst_registered from public.business_profiles p where p.user_id = i.user_id), false)
  or coalesce(i.tax_amount, 0) > 0
  or coalesce(i.tax_type, 'none') <> 'none'
where i.is_tax_invoice is null;

update public.quotations q
set is_gst_quotation =
  coalesce((select p.gst_registered from public.business_profiles p where p.user_id = q.user_id), false)
  or coalesce(q.tax_amount, 0) > 0
where q.is_gst_quotation is null;

alter table public.invoices alter column is_tax_invoice set not null;
alter table public.quotations alter column is_gst_quotation set not null;

-- Set once, when the document is first saved; never changed by an edit.
-- A document may say it is a plain one (an offline phone made it before the
-- switch); it can't claim to be a GST one for a business that isn't.
create or replace function public.invoice_gst_flag()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  registered boolean;
begin
  if tg_op = 'UPDATE' then
    new.is_tax_invoice := old.is_tax_invoice;
    return new;
  end if;
  select coalesce(p.gst_registered, false) into registered
  from public.business_profiles p where p.user_id = new.user_id;
  registered := coalesce(registered, false);
  if new.is_tax_invoice is null then
    new.is_tax_invoice := registered or coalesce(new.tax_amount, 0) > 0;
  elsif new.is_tax_invoice and not registered and coalesce(new.tax_amount, 0) = 0 then
    new.is_tax_invoice := false;
  end if;
  return new;
end;
$$;

drop trigger if exists invoice_gst_flag on public.invoices;
create trigger invoice_gst_flag
  before insert or update on public.invoices
  for each row execute function public.invoice_gst_flag();

create or replace function public.quotation_gst_flag()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  registered boolean;
begin
  if tg_op = 'UPDATE' then
    new.is_gst_quotation := old.is_gst_quotation;
    return new;
  end if;
  select coalesce(p.gst_registered, false) into registered
  from public.business_profiles p where p.user_id = new.user_id;
  registered := coalesce(registered, false);
  if new.is_gst_quotation is null then
    new.is_gst_quotation := registered or coalesce(new.tax_amount, 0) > 0;
  elsif new.is_gst_quotation and not registered and coalesce(new.tax_amount, 0) = 0 then
    new.is_gst_quotation := false;
  end if;
  return new;
end;
$$;

drop trigger if exists quotation_gst_flag on public.quotations;
create trigger quotation_gst_flag
  before insert or update on public.quotations
  for each row execute function public.quotation_gst_flag();

-- 2. The switch -------------------------------------------------------------

alter table public.business_profiles add column if not exists gst_registered_on date;
alter table public.business_profiles add column if not exists gst_switched_at timestamptz;

alter table public.audit_log drop constraint if exists audit_log_action_check;
alter table public.audit_log add constraint audit_log_action_check check (action in (
  'edit', 'delete', 'restore',
  'plan_change', 'password_reset', 'suspend', 'reactivate', 'setting_change',
  'integration_change', 'support_view', 'note_added', 'deletion_started',
  'data_export', 'list_export', 'plan_saved', 'access_given', 'access_removed',
  'tally_rename', 'tally_export', 'admin_login', 'admin_login_failed',
  'gst_switch'
));

-- The GSTIN's format and check digit (the same rule as the app's
-- isValidGstin).
create or replace function public.gstin_is_valid(p_gstin text)
returns boolean
language plpgsql
immutable
set search_path = public
as $$
declare
  code_chars constant text := '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  gstin text := upper(btrim(coalesce(p_gstin, '')));
  total integer := 0;
  product integer;
  i integer;
begin
  if gstin !~ '^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$' then
    return false;
  end if;
  for i in 1..14 loop
    product := (strpos(code_chars, substr(gstin, i, 1)) - 1)
               * case when i % 2 = 0 then 2 else 1 end;
    total := total + product / 36 + product % 36;
  end loop;
  return substr(code_chars, ((36 - total % 36) % 36) + 1, 1) = substr(gstin, 15, 1);
end;
$$;

-- The owner's switch (Settings → Tax and numbering). The app checks the
-- note was ticked and the lookup said "Active" before calling it.
create or replace function public.switch_to_gst(
  p_gstin text,
  p_registration_type text,
  p_registered_on date,
  p_business_state text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  owner uuid := auth.uid();
  before_row public.business_profiles;
  after_row public.business_profiles;
  new_gstin text := upper(btrim(coalesce(p_gstin, '')));
begin
  if owner is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  perform public.require_active_account(owner);
  select * into before_row from public.business_profiles
    where user_id = owner for update;
  if not found then
    raise exception 'Set up your business first.' using errcode = '22000';
  end if;
  if before_row.gst_registered then
    raise exception 'Your business is already registered under GST.' using errcode = '22000';
  end if;
  if not public.gstin_is_valid(new_gstin) then
    raise exception 'Enter a valid GSTIN.' using errcode = '22000';
  end if;
  if coalesce(p_registration_type, '') not in ('Regular', 'Composition', 'Casual', 'Non-resident') then
    raise exception 'Choose the GST registration type.' using errcode = '22000';
  end if;
  if p_registered_on is null or p_registered_on > (now() at time zone 'Asia/Kolkata')::date then
    raise exception 'Enter the date of registration (today or earlier).' using errcode = '22000';
  end if;

  update public.business_profiles set
    gst_registered = true,
    gstin = new_gstin,
    gst_registration_type = p_registration_type,
    gst_registered_on = p_registered_on,
    gst_switched_at = now(),
    business_state = coalesce(nullif(btrim(coalesce(p_business_state, '')), ''), business_state)
  where user_id = owner
  returning * into after_row;

  insert into public.audit_log (business_id, actor_id, action, entity, entity_id, old_values, new_values)
  values (owner, owner, 'gst_switch', 'business_profile', owner,
    jsonb_build_object('gst_registered', before_row.gst_registered, 'gstin', before_row.gstin,
                       'gst_registration_type', before_row.gst_registration_type),
    jsonb_build_object('gst_registered', true, 'gstin', new_gstin,
                       'gst_registration_type', p_registration_type,
                       'gst_registered_on', p_registered_on));

  return to_jsonb(after_row);
end;
$$;
revoke all on function public.switch_to_gst(text, text, date, text) from public, anon;
grant execute on function public.switch_to_gst(text, text, date, text) to authenticated;

-- Turning GST off is the super admin's job (G3), never a profile save.
create or replace function public.business_profile_gst_rules()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if old.gst_registered and not new.gst_registered
     and auth.uid() is not null
     and not public.is_super_admin()
     and coalesce(current_setting('simplek.gst_switch_back', true), '') <> 'on' then
    raise exception 'To turn GST off, email support.simplek@gmail.com.'
      using errcode = '42501', hint = 'GST_OFF_BY_SUPPORT';
  end if;
  return new;
end;
$$;

drop trigger if exists business_profile_gst_rules on public.business_profiles;
create trigger business_profile_gst_rules
  before update of gst_registered on public.business_profiles
  for each row execute function public.business_profile_gst_rules();

-- Super admin: switch a business back to plain invoices. Invoice flags
-- never change; the old GSTIN is kept in the audit entry.
create or replace function public.admin_set_gst_registered(
  p_business uuid,
  p_registered boolean,
  p_reason text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  before_row public.business_profiles;
begin
  perform public.require_super_admin();
  if coalesce(p_registered, true) then
    raise exception 'Only switching back to plain invoices is done here.' using errcode = '22000';
  end if;
  if btrim(coalesce(p_reason, '')) = '' then
    raise exception 'Give a reason.' using errcode = '22000';
  end if;
  select * into before_row from public.business_profiles where user_id = p_business for update;
  if not found or not before_row.gst_registered then
    raise exception 'This business is not registered under GST.' using errcode = '22000';
  end if;
  perform set_config('simplek.gst_switch_back', 'on', true);
  update public.business_profiles
    set gst_registered = false, gstin = '', gst_switched_at = now()
    where user_id = p_business;
  perform set_config('simplek.gst_switch_back', '', true);
  perform public.admin_audit('gst_switch', p_business, 'business_profile',
    jsonb_build_object('gst_registered', true, 'gstin', before_row.gstin,
                       'gst_registration_type', before_row.gst_registration_type,
                       'gst_registered_on', before_row.gst_registered_on),
    jsonb_build_object('gst_registered', false, 'reason', p_reason));
end;
$$;
revoke all on function public.admin_set_gst_registered(uuid, boolean, text) from public, anon;
grant execute on function public.admin_set_gst_registered(uuid, boolean, text) to authenticated;

-- 3. Reports: GSTR-1 counts tax invoices only ------------------------------

create or replace function public.report_summary(
  p_from date default null,
  p_to date default null
)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  with counted as (select * from public.counted_invoices(p_from, p_to)),
  latest as (select max(invoice_date) as day from counted),
  weeks as (
    select w, l.day - (w * 7 + 6) as starts, l.day - (w * 7) as ends
    from latest l, generate_series(3, 0, -1) as w
    where l.day is not null
  )
  select jsonb_build_object(
    'sales', coalesce(sum(total_amount), 0),
    'collected', coalesce(sum(paid_amount), 0),
    'outstanding', coalesce(sum(balance_amount), 0),
    'invoice_count', count(*),
    'paid_count', count(*) filter (where status = 'paid'),
    'pending_count', count(*) filter (where status in ('sent', 'partial', 'overdue')),
    -- Part G: the GSTR-1 figures are over tax invoices only.
    'taxable', coalesce(sum(subtotal) filter (where is_tax_invoice), 0),
    'cgst', coalesce(sum(cgst_amount) filter (where is_tax_invoice), 0),
    'sgst', coalesce(sum(sgst_amount) filter (where is_tax_invoice), 0),
    'igst', coalesce(sum(igst_amount) filter (where is_tax_invoice), 0),
    'tax', coalesce(sum(tax_amount) filter (where is_tax_invoice), 0),
    'b2b_count', count(*) filter (where is_tax_invoice and btrim(customer_gstin) <> ''),
    'b2b_total', coalesce(sum(total_amount) filter (where is_tax_invoice and btrim(customer_gstin) <> ''), 0),
    'b2c_count', count(*) filter (where is_tax_invoice and btrim(customer_gstin) = ''),
    'b2c_total', coalesce(sum(total_amount) filter (where is_tax_invoice and btrim(customer_gstin) = ''), 0),
    'plain_count', count(*) filter (where not is_tax_invoice),
    'weeks', coalesce((
      select jsonb_agg(jsonb_build_object(
        'start', wk.starts,
        'end', wk.ends,
        'sales', coalesce((select sum(c.total_amount) from counted c
                           where c.invoice_date between wk.starts and wk.ends), 0)
      ) order by wk.w desc)
      from weeks wk), '[]'::jsonb)
  )
  from counted;
$$;

create or replace function public.report_gstr1_issues(
  p_from date default null,
  p_to date default null
)
returns table (
  id uuid,
  invoice_number text,
  invoice_date date,
  customer_name text,
  total_amount numeric,
  issues text[]
)
language sql
stable
security definer
set search_path = public
as $$
  select * from (
    select i.id, i.invoice_number, i.invoice_date, i.customer_name, i.total_amount,
      array_remove(array[
        case when btrim(coalesce(i.invoice_number, '')) = '' then 'Missing invoice number' end,
        case when btrim(i.customer_gstin) <> ''
              and upper(btrim(i.customer_gstin)) !~ '^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$'
             then 'Invalid customer GSTIN' end,
        case when i.tax_amount > 0 and btrim(i.place_of_supply) = ''
             then 'Missing place of supply' end,
        case when abs(i.tax_amount - (i.cgst_amount + i.sgst_amount + i.igst_amount)) > 0.02
             then 'GST components do not match total tax' end,
        case when i.igst_amount > 0 and (i.cgst_amount > 0 or i.sgst_amount > 0)
             then 'Invoice mixes IGST and CGST/SGST' end,
        case when abs(i.cgst_amount - i.sgst_amount) > 0.02 and i.igst_amount = 0
             then 'CGST and SGST are not equal' end
      ], null) as issues
    from public.counted_invoices(p_from, p_to) i
    where i.is_tax_invoice
  ) checked
  where cardinality(issues) > 0
  order by invoice_date desc, invoice_number;
$$;

-- 4. Tally: each invoice says whether it is a tax invoice ------------------

create or replace function public.tally_export_data(
  p_business uuid,
  p_from date,
  p_to date
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  business uuid := public.tally_business(p_business);
  result jsonb;
begin
  with profile as (select * from public.business_profiles where user_id = business),
  invs as (
    select i.* from public.invoices i
    where i.user_id = business and i.deleted_at is null
      and i.status not in ('draft', 'cancelled')
      and i.invoice_date between p_from and p_to
  ),
  customer_of as (
    -- The customer record: the linked one, else the first with that name.
    select i.id as invoice_id, c.*
    from public.invoices i
    left join lateral (
      select c.id, c.name, c.phone, c.email, c.address, c.gstin, c.state
      from public.customers c
      where c.user_id = business
        and (c.id = i.customer_id or (i.customer_id is null and lower(btrim(c.name)) = lower(btrim(i.customer_name))))
      order by (c.id = i.customer_id) desc, c.is_active desc, c.created_at
      limit 1) c on true
    where i.user_id = business
  ),
  pays as (
    select p.*, i.invoice_number, i.customer_name,
           row_number() over (partition by p.invoice_id order by p.created_at, p.id) as sequence
    from public.payments p
    join public.invoices i on i.id = p.invoice_id
    where i.user_id = business and i.deleted_at is null
  )
  select jsonb_build_object(
    'company', coalesce((select business_name from profile), ''),
    'gst', coalesce((select gst_registered from profile), false),
    'business_state', (select business_state from profile),
    'settings', (select settings from public.tally_settings where business_id = business),
    'invoices', coalesce((select jsonb_agg(jsonb_build_object(
        'id', i.id, 'invoice_number', i.invoice_number, 'invoice_date', i.invoice_date,
        'due_date', i.due_date, 'customer_name', i.customer_name,
        'customer_gstin', i.customer_gstin, 'place_of_supply', i.place_of_supply,
        'tax_type', i.tax_type, 'total_amount', i.total_amount,
        'is_tax_invoice', i.is_tax_invoice,
        'customer', (select case when co.id is null then null else jsonb_build_object(
            'id', co.id, 'name', co.name, 'phone', co.phone, 'email', co.email,
            'address', co.address, 'gstin', co.gstin, 'state', co.state) end
          from customer_of co where co.invoice_id = i.id),
        'items', coalesce((select jsonb_agg(jsonb_build_object(
            'product_id', it.product_id, 'item_name', coalesce(nullif(btrim(it.item_name), ''), it.product_name), 'quantity', it.quantity,
            'uqc_code', it.uqc_code, 'unit_price', it.unit_price,
            'taxable_amount', it.taxable_amount, 'gst_rate', it.gst_rate,
            'tax_amount', it.tax_amount, 'cgst_amount', it.cgst_amount,
            'sgst_amount', it.sgst_amount, 'igst_amount', it.igst_amount,
            'product_type', pr.product_type, 'hsn_sac_code', pr.hsn_sac_code,
            'product_name', pr.name, 'product_uqc', pr.uqc_code,
            'product_gst_rate', pr.gst_rate) order by it.created_at, it.id)
          from public.invoice_items it
          left join public.products pr on pr.id = it.product_id
          where it.invoice_id = i.id), '[]'::jsonb)
      ) order by i.invoice_date, i.invoice_number) from invs i), '[]'::jsonb),
    'payments', coalesce((select jsonb_agg(jsonb_build_object(
        'id', p.id, 'invoice_id', p.invoice_id, 'invoice_number', p.invoice_number,
        'payment_date', p.payment_date, 'amount', p.amount,
        'payment_method', coalesce(p.payment_method, p.payment_mode), 'sequence', p.sequence,
        'customer_name', p.customer_name,
        'customer', (select case when co.id is null then null else jsonb_build_object(
            'id', co.id, 'name', co.name, 'phone', co.phone, 'email', co.email,
            'address', co.address, 'gstin', co.gstin, 'state', co.state) end
          from customer_of co where co.invoice_id = p.invoice_id)
      ) order by p.payment_date, p.invoice_number, p.sequence)
      from pays p where p.payment_date between p_from and p_to), '[]'::jsonb),
    'exported', coalesce((select jsonb_agg(jsonb_build_object('guid', e.guid,
        'first_exported_at', e.first_exported_at))
      from public.tally_exports e where e.business_id = business), '[]'::jsonb),
    'exported_then_deleted', coalesce((select jsonb_agg(jsonb_build_object(
        'number', i.invoice_number, 'invoice_date', i.invoice_date,
        'exported_at', e.first_exported_at) order by i.invoice_date)
      from public.tally_exports e
      join public.invoices i on e.guid = 'simplek-sales-' || i.id
      where e.business_id = business and i.user_id = business and i.deleted_at is not null), '[]'::jsonb),
    'report', (select jsonb_build_object('invoices', count(*), 'taxable', coalesce(sum(subtotal), 0),
        'cgst', coalesce(sum(cgst_amount), 0), 'sgst', coalesce(sum(sgst_amount), 0),
        'igst', coalesce(sum(igst_amount), 0), 'total', coalesce(sum(total_amount), 0)) from invs)
  ) into result;
  return result;
end;
$$;

notify pgrst, 'reload schema';
commit;
